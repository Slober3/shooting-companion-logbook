#include "opencv_candidate_detector.hpp"

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <iostream>
#include <opencv2/imgproc.hpp>
#include <opencv2/imgcodecs.hpp>
#include <stdexcept>
#include <string>

#include "vision_core/vision_core.hpp"

namespace {

void require(bool condition, const std::string& message) {
  if (!condition) throw std::runtime_error(message);
}

double distance(const sc::vision::CandidateImpact& candidate, double x, double y) {
  return std::hypot(candidate.card_x_mm - x, candidate.card_y_mm - y);
}

const sc::vision::CandidateImpact* find_near(
    const std::vector<sc::vision::CandidateImpact>& candidates, double card_x_mm, double card_y_mm,
    double tolerance_mm) {
  for (const auto& candidate : candidates) {
    if (distance(candidate, card_x_mm, card_y_mm) <= tolerance_mm) {
      return &candidate;
    }
  }
  return nullptr;
}

cv::Mat make_synthetic_card(int black_core_radius = 7) {
  cv::Mat card(880, 880, CV_8U, cv::Scalar(225));
  const cv::Point center(440, 440);
  cv::circle(card, center, 180, cv::Scalar(35), cv::FILLED, cv::LINE_AA);
  for (const auto radius : {40, 120, 200, 280, 360}) {
    cv::circle(card, center, radius, cv::Scalar(90), 2, cv::LINE_AA);
  }

  // A long printed feature: it must not become a hole proposal.
  cv::rectangle(card, cv::Rect(90, 330, 100, 5), cv::Scalar(45), cv::FILLED);

  // A large, uniform patch. Its edge is intentionally high contrast, but it is
  // not an impact.
  cv::circle(card, center, 62, cv::Scalar(244), cv::FILLED, cv::LINE_AA);

  // Isolated hole in the light zone with a bright torn-paper edge.
  cv::circle(card, cv::Point(160, 160), 12, cv::Scalar(248), cv::FILLED, cv::LINE_AA);
  cv::circle(card, cv::Point(160, 160), 8, cv::Scalar(15), cv::FILLED, cv::LINE_AA);

  // Isolated hole in the black zone. The dark core alone blends into the
  // target, so the fibre ring must provide the decisive evidence.
  cv::circle(card, cv::Point(545, 440), 13, cv::Scalar(225), cv::FILLED, cv::LINE_AA);
  cv::circle(card, cv::Point(545, 440), black_core_radius, cv::Scalar(8), cv::FILLED, cv::LINE_AA);

  // Two visibly merged holes in the light zone. They may produce one proposal,
  // but it must be marked as a possible overlap, never as inferred
  // multiplicity.
  cv::circle(card, cv::Point(675, 185), 12, cv::Scalar(248), cv::FILLED, cv::LINE_AA);
  cv::circle(card, cv::Point(691, 185), 12, cv::Scalar(248), cv::FILLED, cv::LINE_AA);
  cv::circle(card, cv::Point(675, 185), 10, cv::Scalar(18), cv::FILLED, cv::LINE_AA);
  cv::circle(card, cv::Point(691, 185), 10, cv::Scalar(18), cv::FILLED, cv::LINE_AA);

  // Deterministic illumination gradient exercises local normalization.
  for (int row = 0; row < card.rows; ++row) {
    auto* pixels = card.ptr<std::uint8_t>(row);
    for (int column = 0; column < card.cols; ++column) {
      const auto adjustment =
          static_cast<int>(std::round((column / static_cast<double>(card.cols - 1) - 0.5) * 32.0));
      pixels[column] = static_cast<std::uint8_t>(
          std::clamp(static_cast<int>(pixels[column]) + adjustment, 0, 255));
    }
  }
  return card;
}

cv::Mat make_ring_only_card() {
  cv::Mat card(880, 880, CV_8U, cv::Scalar(225));
  const cv::Point center(440, 440);
  cv::circle(card, center, 180, cv::Scalar(35), cv::FILLED, cv::LINE_AA);
  for (const auto radius : {40, 120, 200, 280, 360}) {
    cv::circle(card, center, radius, cv::Scalar(90), 2, cv::LINE_AA);
  }
  return card;
}

sc::vision::AnalyzeRequest make_request() {
  sc::vision::AnalyzeRequest request;
  request.card_width_mm = 220.0;
  request.card_height_mm = 220.0;
  request.projectile_diameter_mm = 5.0;
  request.line_thickness_mm = 0.5;
  request.ring_outer_diameters_mm = {20.0, 60.0, 100.0, 140.0, 180.0};
  request.options.canonical_pixels_per_mm = 4.0;
  request.options.enable_candidate_detection = true;
  return request;
}

void test_dual_zone_detection() {
  const auto card = make_synthetic_card();
  const auto request = make_request();
  const auto detection = sc::vision::detect_candidates_on_canonical(
      card, request, cv::Mat::eye(3, 3, CV_64F), card.size());

  const auto light = find_near(detection.candidates, -70.0, -70.0, 5.0);
  require(light != nullptr, "Light-zone impact was not detected");
  require(light->evidence.zone == "light", "Light-zone impact was classified in the wrong zone");
  require(light->evidence.dark_core_contrast > 0.05,
          "Light-zone dark-core evidence was not measured");

  const auto black = find_near(detection.candidates, 26.25, 0.0, 5.0);
  require(black != nullptr, "Black-zone impact was not detected");
  require(black->evidence.zone == "black", "Black-zone impact was classified in the wrong zone");
  require(black->evidence.fiber_edge_contrast > 0.03, "Black-zone fibre evidence was not measured");

  // The uniform sticker occupies the card centre. No proposal should be close
  // to its edge or centre in the absence of a real hole.
  require(find_near(detection.candidates, 0.0, 0.0, 12.0) == nullptr,
          "Uniform patch produced a false impact candidate");
  require(find_near(detection.candidates, -75.0, -27.5, 10.0) == nullptr,
          "Long printed feature produced a false impact candidate");
  require(detection.diagnostics.rejected_print_count > 0,
          "Synthetic print suppression was not exercised");
  require(detection.diagnostics.expected_diameter_px > 0.0,
          "Expected projectile diameter is absent from diagnostics");
  require(detection.diagnostics.light_seed_pixel_count > 0,
          "Light-zone detector produced no seed pixels");
  require(detection.diagnostics.black_seed_pixel_count > 0,
          "Black-zone detector produced no seed pixels");
  require(detection.diagnostics.high_confidence_count +
                  detection.diagnostics.medium_confidence_count +
                  detection.diagnostics.low_confidence_count ==
              detection.candidates.size(),
          "Confidence diagnostics do not match surviving proposals");
  for (const auto& candidate : detection.candidates) {
    require(std::isfinite(candidate.evidence.detector_response) &&
                candidate.evidence.detector_response >= 0.0,
            "Candidate detector response is invalid");
  }
}

void test_ring_only_card_has_no_proposals() {
  const auto card = make_ring_only_card();
  const auto request = make_request();
  const auto detection = sc::vision::detect_candidates_on_canonical(
      card, request, cv::Mat::eye(3, 3, CV_64F), card.size());
  if (!detection.candidates.empty()) {
    sc::vision::AnalyzeResult debug;
    debug.candidates = detection.candidates;
    std::cerr << debug.to_json() << '\n';
  }
  require(detection.candidates.empty(), "Clean ring-only card produced false impact proposals");
  require(detection.diagnostics.raw_component_count ==
              detection.diagnostics.rejected_too_small_count +
                  detection.diagnostics.rejected_too_large_count +
                  detection.diagnostics.rejected_geometry_count +
                  detection.diagnostics.rejected_print_count +
                  detection.diagnostics.rejected_weak_evidence_count,
          "Rejected component diagnostics do not explain an empty result");
}

void test_overlap_evidence_and_json() {
  const auto card = make_synthetic_card();
  const auto request = make_request();
  auto detection = sc::vision::detect_candidates_on_canonical(
      card, request, cv::Mat::eye(3, 3, CV_64F), card.size());
  const auto overlap = find_near(detection.candidates, 60.75, -63.75, 8.0);
  require(overlap != nullptr, "Merged visible holes were not proposed");
  require(overlap->evidence.possible_overlap, "Merged component lacks possible-overlap status");
  require(overlap->evidence.distance_transform_peak_count >= 1,
          "Overlap evidence did not contain distance-transform peaks");
  require(detection.diagnostics.possible_overlap_count >= 1,
          "Overlap diagnostic counter was not updated");

  sc::vision::AnalyzeResult result;
  result.candidates = std::move(detection.candidates);
  const auto json = result.to_json();
  require(json.find("\"detectorEvidence\"") != std::string::npos,
          "Structured detector evidence is absent from JSON");
  require(json.find("\"possibleOverlap\":true") != std::string::npos,
          "Overlap status is absent from JSON");
}

void test_determinism() {
  const auto card = make_synthetic_card();
  const auto request = make_request();
  const auto first = sc::vision::detect_candidates_on_canonical(
      card, request, cv::Mat::eye(3, 3, CV_64F), card.size());
  const auto second = sc::vision::detect_candidates_on_canonical(
      card, request, cv::Mat::eye(3, 3, CV_64F), card.size());
  require(first.candidates.size() == second.candidates.size(),
          "Detector output count is not deterministic");
  for (std::size_t index = 0; index < first.candidates.size(); ++index) {
    require(first.candidates[index].id == second.candidates[index].id,
            "Candidate identity is not deterministic");
    require(
        std::abs(first.candidates[index].card_x_mm - second.candidates[index].card_x_mm) < 1e-12 &&
            std::abs(first.candidates[index].card_y_mm - second.candidates[index].card_y_mm) <
                1e-12,
        "Candidate coordinates are not deterministic");
  }
}

void test_thin_rim_black_hole() {
  const auto card = make_synthetic_card(9);
  const auto detected = sc::vision::detect_candidates_on_canonical(
      card, make_request(), cv::Mat::eye(3, 3, CV_64F), card.size());
  require(find_near(detected.candidates, 26.25, 0.0, 5.0) != nullptr,
          "Thin fibre rim erased dark-core evidence");
}

void test_fullsize_issf_pipeline() {
  cv::Mat image(2200, 2200, CV_8U, cv::Scalar(254));
  cv::circle(image, {1100, 1100}, 400, cv::Scalar(28), cv::FILLED);
  auto request = make_request();
  request.card_width_mm = 550;
  request.card_height_mm = 550;
  request.projectile_diameter_mm = 5.6;
  request.line_thickness_mm = 0.2;
  request.ring_outer_diameters_mm.clear();
  for (int i = 1; i <= 10; ++i) {
    request.ring_outer_diameters_mm.push_back(i * 50.0);
    cv::circle(image, {1100, 1100}, i * 100, cv::Scalar(i <= 4 ? 160 : 80), 1, cv::LINE_AA);
  }
  cv::circle(image, {1252, 1164}, 13, cv::Scalar(250), cv::FILLED);
  cv::circle(image, {1252, 1164}, 9, cv::Scalar(5), cv::FILLED);
  cv::putText(image, "TEST 7", {25, 90}, cv::FONT_HERSHEY_SIMPLEX, 2.1, cv::Scalar(10), 7);
  cv::circle(image, {95, 97}, 11, cv::Scalar(20), cv::FILLED);
  cv::circle(image, {2040, 1100}, 11, cv::Scalar(20), cv::FILLED);
  request.image_path = "synthetic-fullsize.jpg";
  require(cv::imwrite(request.image_path, image), "Cannot write generated fixture");
  request.manual_source_corners_normalized =
      std::vector<sc::vision::Point>{{0, 0}, {1, 0}, {1, 1}, {0, 1}};
  request.options.minimum_long_side_px = 1200;
  const auto result = sc::vision::analyze(request);
  if (result.candidates.empty()) std::cerr << result.to_json() << '\n';
  require(result.status == sc::vision::AnalysisStatus::completed,
          "Fullsize pipeline did not complete");
  require(find_near(result.candidates, 38, 16, 3) != nullptr,
          "Fullsize ISSF pipeline lost known isolated hole");
  require(find_near(result.candidates, 235, 0, 3) != nullptr, "Outer scoring zone cropped");
  require(find_near(result.candidates, -251, -251, 70) == nullptr,
          "Corner label became a proposal");
  for (const auto& issue : result.quality.issues)
    require(issue.code != "overexposed",
            "Clear printed rings on bright paper: support=" +
                std::to_string(result.diagnostic_metrics.at("ring_support")) +
                " clipped=" + std::to_string(result.quality.bright_clipped_fraction.value_or(1)) +
                " glare=" + std::to_string(result.diagnostic_metrics.count("local_glare")));
}

void test_print_artifacts_and_shadows() {
  auto sheet = make_ring_only_card();
  // Neutral printed labels, staple and two clearly larger paper patches.
  cv::putText(sheet, "7", {428, 690}, cv::FONT_HERSHEY_SIMPLEX, .7, cv::Scalar(40), 2);
  cv::putText(sheet, "8", {150, 440}, cv::FONT_HERSHEY_SIMPLEX, .7, cv::Scalar(40), 2);
  cv::rectangle(sheet, {230, 215}, {268, 219}, cv::Scalar(0), cv::FILLED);
  cv::rectangle(sheet, {265, 640}, {321, 690}, cv::Scalar(255), cv::FILLED);
  cv::circle(sheet, {480, 461}, 29, cv::Scalar(238), cv::FILLED);
  sheet(cv::Rect(350, 0, 180, 880)) *= .78;
  const auto detected = sc::vision::detect_candidates_on_canonical(
      sheet, make_request(), cv::Mat::eye(3, 3, CV_64F), sheet.size());
  std::cout << "VIS-05-07 artifacts: " << detected.candidates.size() << "\n";
  require(detected.candidates.empty(), "Print or shadow on an unmarked sheet became a proposal");
  require(find_near(detected.candidates, -47.5, -55.75, 6) == nullptr,
          "A narrow staple was incorrectly proposed");
  require(find_near(detected.candidates, 10, 5.25, 8) == nullptr,
          "A flat large patch was incorrectly proposed");
}

void test_ring_intersection() {
  auto sheet = make_ring_only_card();
  for (const auto& p : {cv::Point(640, 440), cv::Point(440, 320)}) {
    cv::circle(sheet, p, 13, cv::Scalar(243), cv::FILLED, cv::LINE_AA);
    cv::circle(sheet, p, 9, cv::Scalar(10), cv::FILLED, cv::LINE_AA);
  }
  const auto detected = sc::vision::detect_candidates_on_canonical(
      sheet, make_request(), cv::Mat::eye(3, 3, CV_64F), sheet.size());
  require(find_near(detected.candidates, 50, 0, 2) != nullptr, "Light ring intersection missed");
  require(find_near(detected.candidates, 0, -30, 2) != nullptr, "Dark ring intersection missed");
  // Painting the same opaque disk again carries no additional evidence.
  auto single = make_ring_only_card();
  cv::circle(single, {640, 440}, 13, cv::Scalar(243), cv::FILLED);
  cv::circle(single, {640, 440}, 9, cv::Scalar(10), cv::FILLED);
  auto twice = single.clone();
  cv::circle(twice, {640, 440}, 9, cv::Scalar(10), cv::FILLED);
  require(cv::countNonZero(single != twice) == 0, "Fully hidden fixture differs");
  const auto merged = sc::vision::detect_candidates_on_canonical(
      twice, make_request(), cv::Mat::eye(3, 3, CV_64F), twice.size());
  require(std::count_if(merged.candidates.begin(), merged.candidates.end(),
                        [](const auto& p) { return distance(p, 50, 0) < 4; }) == 1,
          "Invented a second point from identical pixels");
}

void test_photo_conditions() {
  cv::Mat card(1600, 1600, CV_8U, cv::Scalar(223));
  cv::circle(card, {800, 800}, 291, cv::Scalar(24), cv::FILLED);
  auto req = make_request();
  req.card_width_mm = 550;
  req.card_height_mm = 550;
  req.line_thickness_mm = .2;
  req.ring_outer_diameters_mm.clear();
  req.options.minimum_long_side_px = 1200;
  for (int i = 1; i <= 10; i++) {
    cv::circle(card, {800, 800}, cvRound(i * 1600 / 22.), cv::Scalar(i <= 4 ? 170 : 85), 2,
               cv::LINE_AA);
    req.ring_outer_diameters_mm.push_back(50 * i);
  }
  const cv::Point2f src[] = {{0, 0}, {1599, 0}, {1599, 1599}, {0, 1599}};
  const cv::Point2f dst[] = {{148, 160}, {1800, 102}, {1735, 1775}, {95, 1700}};
  cv::Mat angled;
  cv::warpPerspective(card, angled, cv::getPerspectiveTransform(src, dst), {1900, 1900},
                      cv::INTER_LINEAR, cv::BORDER_CONSTANT, cv::Scalar(50));
  req.image_path = "synthetic-light.png";
  auto analyze = [&](const cv::Mat& img) {
    require(cv::imwrite(req.image_path, img), "Cannot write condition fixture");
    return sc::vision::analyze(req);
  };
  const auto warped = analyze(angled);
  require(warped.status == sc::vision::AnalysisStatus::completed,
          "Mild perspective could not be registered");
  require(warped.candidates.empty(), "Clean oblique print has false proposals");
  const auto clipped = analyze(angled(cv::Rect(230, 0, 1670, 1900)));
  require(clipped.status != sc::vision::AnalysisStatus::completed,
          "Cut paper edges must go to review");
  cv::Mat blur;
  cv::GaussianBlur(angled, blur, {55, 55}, 15);
  const auto poor = analyze(blur);
  require(poor.status != sc::vision::AnalysisStatus::completed && poor.candidates.empty(),
          "Very blurred page was accepted");
  require(sc::vision::inspect_paper(req.image_path).find("\"blur\"") != std::string::npos,
          "Missing warning for strong blur");
  cv::circle(angled, {910, 935}, 88, cv::Scalar(255), cv::FILLED);
  const auto light = analyze(angled);
  require(light.diagnostic_metrics.count("local_glare") > 0 &&
              sc::vision::inspect_paper(req.image_path).find("\"glare\"") != std::string::npos,
          "Missing glare warning");
}
}  // namespace

int main() {
  try {
    test_dual_zone_detection();
    test_ring_only_card_has_no_proposals();
    test_overlap_evidence_and_json();
    test_determinism();
    test_thin_rim_black_hole();
    test_fullsize_issf_pipeline();
    test_ring_intersection();
    test_print_artifacts_and_shadows();
    test_photo_conditions();
    std::cout << "opencv_candidate_detector_tests: all tests passed\n";
    return 0;
  } catch (const std::exception& error) {
    std::cerr << "opencv_candidate_detector_tests: " << error.what() << '\n';
    return 1;
  }
}
