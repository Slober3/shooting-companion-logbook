#include "opencv_backend.hpp"

#include <algorithm>
#include <array>
#include <cmath>
#include <opencv2/imgcodecs.hpp>
#include <opencv2/imgproc.hpp>
#include <stdexcept>
#include <vector>

#include "opencv_candidate_detector.hpp"

namespace sc::vision {
namespace {

constexpr double kPi = 3.14159265358979323846;

double distance(cv::Point2f first, cv::Point2f second) {
  const auto x = first.x - second.x;
  const auto y = first.y - second.y;
  return std::sqrt(x * x + y * y);
}

std::array<cv::Point2f, 4> order_corners(const std::vector<cv::Point>& polygon) {
  std::array<cv::Point2f, 4> ordered{};
  std::vector<cv::Point2f> points;
  for (const auto& point : polygon) {
    points.emplace_back(static_cast<float>(point.x), static_cast<float>(point.y));
  }
  ordered[0] = *std::min_element(points.begin(), points.end(),
                                 [](auto a, auto b) { return a.x + a.y < b.x + b.y; });
  ordered[2] = *std::max_element(points.begin(), points.end(),
                                 [](auto a, auto b) { return a.x + a.y < b.x + b.y; });
  ordered[1] = *std::max_element(points.begin(), points.end(),
                                 [](auto a, auto b) { return a.x - a.y < b.x - b.y; });
  ordered[3] = *std::min_element(points.begin(), points.end(),
                                 [](auto a, auto b) { return a.x - a.y < b.x - b.y; });
  return ordered;
}

std::optional<std::array<cv::Point2f, 4>> find_card(const cv::Mat& gray) {
  cv::Mat blurred;
  cv::GaussianBlur(gray, blurred, cv::Size(5, 5), 0.0);
  cv::Mat edges;
  cv::Canny(blurred, edges, 50, 150);
  cv::morphologyEx(edges, edges, cv::MORPH_CLOSE,
                   cv::getStructuringElement(cv::MORPH_RECT, cv::Size(7, 7)));
  std::vector<std::vector<cv::Point>> contours;
  cv::findContours(edges, contours, cv::RETR_LIST, cv::CHAIN_APPROX_SIMPLE);
  const auto minimum_area = gray.cols * gray.rows * 0.20;
  double best_area = 0.0;
  std::optional<std::array<cv::Point2f, 4>> best;
  for (const auto& contour : contours) {
    const auto perimeter = cv::arcLength(contour, true);
    std::vector<cv::Point> polygon;
    cv::approxPolyDP(contour, polygon, 0.02 * perimeter, true);
    if (polygon.size() != 4 || !cv::isContourConvex(polygon)) continue;
    const auto area = std::abs(cv::contourArea(polygon));
    if (area >= minimum_area && area > best_area) {
      best_area = area;
      best = order_corners(polygon);
    }
  }
  return best;
}

double perspective_heuristic(const std::array<cv::Point2f, 4>& corners, double width,
                             double height) {
  const std::array<double, 4> sides = {
      distance(corners[0], corners[1]) / width, distance(corners[1], corners[2]) / height,
      distance(corners[2], corners[3]) / width, distance(corners[3], corners[0]) / height};
  const auto [minimum, maximum] = std::minmax_element(sides.begin(), sides.end());
  if (*maximum <= 0.0) return 90.0;
  return std::acos(std::clamp(*minimum / *maximum, 0.0, 1.0)) * 180.0 / kPi;
}

GrayImage to_gray_image(const cv::Mat& gray) {
  GrayImage image;
  image.width = gray.cols;
  image.height = gray.rows;
  image.pixels.reserve(static_cast<std::size_t>(gray.cols * gray.rows));
  if (gray.isContinuous()) {
    image.pixels.assign(gray.data, gray.data + gray.total());
  } else {
    for (int row = 0; row < gray.rows; ++row) {
      image.pixels.insert(image.pixels.end(), gray.ptr<std::uint8_t>(row),
                          gray.ptr<std::uint8_t>(row) + gray.cols);
    }
  }
  return image;
}

bool rings_support_registration(const cv::Mat& canonical) {
  cv::Mat reduced;
  const auto scale = std::min(1.0, 1200.0 / std::max(canonical.cols, canonical.rows));
  cv::resize(canonical, reduced, cv::Size(), scale, scale, cv::INTER_AREA);
  cv::medianBlur(reduced, reduced, 5);
  std::vector<cv::Vec3f> circles;
  cv::HoughCircles(reduced, circles, cv::HOUGH_GRADIENT, 1.2, 12, 120, 40, 8,
                   std::min(reduced.cols, reduced.rows) / 2);
  const cv::Point2f center(reduced.cols / 2.0f, reduced.rows / 2.0f);
  const auto center_tolerance = std::min(reduced.cols, reduced.rows) * 0.08;
  return std::count_if(circles.begin(), circles.end(), [&](const cv::Vec3f& circle) {
           return distance(cv::Point2f(circle[0], circle[1]), center) <= center_tolerance;
         }) >= 3;
}

// Check the selected printed design independently of the paper rectangle.
// Look for circular ink transitions close to the radii in the card snapshot.
// A paper contour alone cannot distinguish the two square ISSF layouts.
double ring_support(const cv::Mat& gray, const AnalyzeRequest& request) {
  if (request.ring_outer_diameters_mm.empty()) return 0;
  const double density = gray.cols / request.card_width_mm;
  const double delta = std::clamp(request.line_thickness_mm * density + 1.0, 2.0, 7.0);
  int supported = 0;
  for (const double diameter : request.ring_outer_diameters_mm) {
    const double radius = diameter * density / 2.0;
    int angles = 0;
    for (int step = 0; step < 80; ++step) {
      const auto a = 2 * kPi * step / 80.0;
      int low = 255, high = 0;
      for (int offset = -static_cast<int>(delta) - 2; offset <= delta + 2; ++offset) {
        const int x = cvRound(gray.cols * 0.5 + (radius + offset) * std::cos(a));
        const int y = cvRound(gray.rows * 0.5 + (radius + offset) * std::sin(a));
        if (x < 0 || y < 0 || x >= gray.cols || y >= gray.rows) continue;
        const int value = gray.at<std::uint8_t>(y, x);
        low = std::min(low, value);
        high = std::max(high, value);
      }
      if (high - low >= 22) ++angles;
    }
    if (angles >= 32) ++supported;
  }
  return static_cast<double>(supported) / request.ring_outer_diameters_mm.size();
}

bool possible_reflection(const cv::Mat& gray) {
  cv::Mat small;
  cv::resize(gray, small, {320, 320}, 0, 0, cv::INTER_AREA);
  cv::Mat bright;
  cv::threshold(small, bright, 251, 255, cv::THRESH_BINARY);
  std::vector<std::vector<cv::Point>> regions;
  cv::findContours(bright, regions, cv::RETR_EXTERNAL, cv::CHAIN_APPROX_SIMPLE);
  for (const auto& region : regions) {
    const auto area = cv::contourArea(region);
    if (area < 360 || area > 16000) continue;
    const auto box = cv::boundingRect(region);
    if (box.width < 15 || box.height < 15 || area < 0.44 * box.area()) continue;
    const auto surround = (box + cv::Size(20, 20) - cv::Point(10, 10)) & cv::Rect(0, 0, 320, 320);
    if (cv::mean(small(surround))[0] < 222) return true;
  }
  return false;
}

}  // namespace

bool opencv_backend_available() noexcept { return true; }

AnalyzeResult analyze_with_opencv(const AnalyzeRequest& request) {
  AnalyzeResult result;
  result.provenance.backend = Backend::open_cv;
  result.provenance.capabilities = {"imageMetadata", "grayscaleQuality", "registration",
                                    "candidates"};
  result.provenance.algorithm_versions = {{"quality", "paper-quality-v3"},
                                          {"registration", "contour-profile-v3"},
                                          {"candidates", "paper-dual-zone-v2"}};
  result.warnings.push_back({"experimentalBackend",
                             "Deze klassieke beeldbackend is experimenteel; "
                             "alle kandidaten vereisen controle."});

  const auto source = cv::imread(request.image_path, cv::IMREAD_COLOR);
  if (source.empty()) {
    result.status = AnalysisStatus::failed;
    result.quality.status = QualityStatus::not_analyzed;
    result.registration.status = RegistrationStatus::not_analyzed;
    result.warnings.push_back({"imageUnreadable", "Het beeldbestand kon niet worden gedecodeerd."});
    return result;
  }
  if (request.cancelled()) {
    throw std::runtime_error("Vision analysis cancelled");
  }
  cv::Mat gray;
  cv::cvtColor(source, gray, cv::COLOR_BGR2GRAY);
  result.quality = assess_quality(to_gray_image(gray), request.options.minimum_long_side_px);
  const bool reflection = possible_reflection(gray);
  if (reflection) {
    result.diagnostic_metrics["local_glare"] = 1.0;
    if (result.quality.status == QualityStatus::accepted)
      result.quality.status = QualityStatus::review;
  }
  if (result.quality.status == QualityStatus::rejected) {
    result.status = AnalysisStatus::not_analyzed;
    result.registration.status = RegistrationStatus::not_analyzed;
    result.warnings.push_back(
        {"qualityRejected", "De kwaliteitscontrole blokkeerde verdere analyse."});
    return result;
  }
  if (request.cancelled()) {
    throw std::runtime_error("Vision analysis cancelled");
  }

  std::optional<std::array<cv::Point2f, 4>> corners;
  const auto uses_manual_alignment = request.manual_source_corners_normalized.has_value();
  if (uses_manual_alignment) {
    std::array<cv::Point2f, 4> manual{};
    for (std::size_t index = 0; index < 4; ++index) {
      const auto point = (*request.manual_source_corners_normalized)[index];
      manual[index] = cv::Point2f(static_cast<float>(point.x * source.cols),
                                  static_cast<float>(point.y * source.rows));
    }
    corners = manual;
  } else {
    corners = find_card(gray);
  }
  if (!corners) {
    result.diagnostic_metrics["check_edges"] = 1.0;
    result.status = AnalysisStatus::not_analyzed;
    result.registration.status = RegistrationStatus::manual_alignment_required;
    result.warnings.push_back(
        {"registrationFailed", "Geen betrouwbare kaartvierhoek gevonden; lijn handmatig uit."});
    return result;
  }
  if (!uses_manual_alignment &&
      std::any_of(corners->begin(), corners->end(), [&](const cv::Point2f& p) {
        const auto m = request.options.minimum_card_margin_fraction;
        return p.x < gray.cols * m || p.x > gray.cols * (1 - m) || p.y < gray.rows * m ||
               p.y > gray.rows * (1 - m);
      })) {
    result.diagnostic_metrics["check_edges"] = 1.0;
    result.quality.issues.push_back({"clippedTarget", IssueSeverity::warning,
                                     "Controleer of alle papierranden zichtbaar zijn.",
                                     std::nullopt, std::nullopt});
    result.registration.status = RegistrationStatus::manual_alignment_required;
    result.status = AnalysisStatus::not_analyzed;
    return result;
  }
  const auto angle = perspective_heuristic(*corners, request.card_width_mm, request.card_height_mm);
  result.registration.estimated_perspective_angle_degrees = angle;
  if (!uses_manual_alignment && angle > request.options.maximum_perspective_angle_degrees) {
    result.status = AnalysisStatus::not_analyzed;
    result.registration.status = RegistrationStatus::manual_alignment_required;
    result.warnings.push_back({"registrationFailed", "De geschatte perspectiefhoek is te groot."});
    return result;
  }
  const auto width = std::clamp(
      static_cast<int>(std::round(request.card_width_mm * request.options.canonical_pixels_per_mm)),
      256, 4096);
  const auto height =
      std::clamp(static_cast<int>(
                     std::round(request.card_height_mm * request.options.canonical_pixels_per_mm)),
                 256, 4096);
  const std::array<cv::Point2f, 4> destination = {
      cv::Point2f(0, 0), cv::Point2f(static_cast<float>(width - 1), 0),
      cv::Point2f(static_cast<float>(width - 1), static_cast<float>(height - 1)),
      cv::Point2f(0, static_cast<float>(height - 1))};
  const std::vector<cv::Point2f> source_points(corners->begin(), corners->end());
  const std::vector<cv::Point2f> destination_points(destination.begin(), destination.end());
  const cv::Mat transform = cv::getPerspectiveTransform(source_points, destination_points);
  const cv::Mat canonical_to_source = transform.inv();
  cv::Mat canonical;
  cv::warpPerspective(gray, canonical, transform, cv::Size(width, height));
  if (request.cancelled()) {
    throw std::runtime_error("Vision analysis cancelled");
  }
  if (request.bull_regions.empty())
    result.diagnostic_metrics["ring_support"] = ring_support(canonical, request);
  // White paper often clips globally even though all fine lines are visible.
  // Keep the measurements, but suppress the global alarm only with evidence
  // of intact printing and when there is no isolated glare patch.
  if (!reflection && request.bull_regions.empty() &&
      result.diagnostic_metrics["ring_support"] >= .90 &&
      result.quality.bright_clipped_fraction.value_or(1) < .95) {
    auto& issues = result.quality.issues;
    issues.erase(std::remove_if(issues.begin(), issues.end(),
                                [](const auto& issue) { return issue.code == "overexposed"; }),
                 issues.end());
    if (issues.empty()) result.quality.status = QualityStatus::accepted;
  }
  if (!uses_manual_alignment && request.bull_regions.empty() &&
      result.diagnostic_metrics["ring_support"] < 0.6) {
    result.status = AnalysisStatus::not_analyzed;
    result.registration.status = RegistrationStatus::manual_alignment_required;
    result.warnings.push_back({"registrationFailed",
                               "De kaartcontour werd gevonden maar de concentrische ringen "
                               "bevestigen de registratie niet."});
    return result;
  }

  result.registration.status = RegistrationStatus::registered;
  result.registration.algorithm_version =
      uses_manual_alignment ? "manual-corners-v1" : "contour-profile-v3";
  result.registration.estimated_perspective_angle_degrees = angle;
  for (const auto& corner : *corners) {
    result.registration.ordered_source_corners_normalized.push_back(
        {corner.x / source.cols, corner.y / source.rows});
  }
  const std::vector<cv::Point2f> normalized_source_points = {
      {static_cast<float>((*corners)[0].x / source.cols),
       static_cast<float>((*corners)[0].y / source.rows)},
      {static_cast<float>((*corners)[1].x / source.cols),
       static_cast<float>((*corners)[1].y / source.rows)},
      {static_cast<float>((*corners)[2].x / source.cols),
       static_cast<float>((*corners)[2].y / source.rows)},
      {static_cast<float>((*corners)[3].x / source.cols),
       static_cast<float>((*corners)[3].y / source.rows)}};
  const std::vector<cv::Point2f> card_mm_points = {
      {static_cast<float>(-request.card_width_mm / 2.0),
       static_cast<float>(-request.card_height_mm / 2.0)},
      {static_cast<float>(request.card_width_mm / 2.0),
       static_cast<float>(-request.card_height_mm / 2.0)},
      {static_cast<float>(request.card_width_mm / 2.0),
       static_cast<float>(request.card_height_mm / 2.0)},
      {static_cast<float>(-request.card_width_mm / 2.0),
       static_cast<float>(request.card_height_mm / 2.0)}};
  const auto source_normalized_to_card_mm =
      cv::getPerspectiveTransform(normalized_source_points, card_mm_points);
  std::vector<double> matrix;
  matrix.reserve(9);
  for (int row = 0; row < 3; ++row) {
    for (int column = 0; column < 3; ++column) {
      matrix.push_back(source_normalized_to_card_mm.at<double>(row, column));
    }
  }
  result.registration.source_normalized_to_card_mm_homography = std::move(matrix);
  result.status = AnalysisStatus::completed;
  if (request.options.enable_candidate_detection) {
    if (request.cancelled()) {
      throw std::runtime_error("Vision analysis cancelled");
    }
    CandidateDetectionResult detection;
    if (request.bull_regions.empty())
      detection =
          detect_candidates_on_canonical(canonical, request, canonical_to_source, source.size());
    if (!request.bull_regions.empty()) {
      detection.candidates.clear();
      // Warp each bull directly from the source. A3 card overview downsampling
      // must not destroy the small entry holes needed for BR50 scoring.
      const auto density =
          std::clamp(std::max(distance((*corners)[0], (*corners)[1]) / request.card_width_mm,
                              distance((*corners)[0], (*corners)[3]) / request.card_height_mm),
                     2.0, 32.0);
      int registered_bulls = 0;
      for (std::size_t index = 0; index < request.bull_regions.size(); ++index) {
        if (request.cancelled()) throw std::runtime_error("Vision analysis cancelled");
        const auto& bull = request.bull_regions[index];
        const int pw = std::max(64, static_cast<int>(std::round(bull.width_mm * density)));
        const int ph = std::max(64, static_cast<int>(std::round(bull.height_mm * density)));
        const auto left = bull.x_mm - bull.width_mm / 2.0;
        const auto top = bull.y_mm - bull.height_mm / 2.0;
        const cv::Mat patch_to_mm(cv::Matx33d(bull.width_mm / (pw - 1), 0, left, 0,
                                              bull.height_mm / (ph - 1), top, 0, 0, 1));
        const cv::Mat normalized_to_pixels(
            cv::Matx33d(source.cols, 0, 0, 0, source.rows, 0, 0, 0, 1));
        const cv::Mat patch_to_source =
            normalized_to_pixels * source_normalized_to_card_mm.inv() * patch_to_mm;
        cv::Mat patch;
        cv::warpPerspective(gray, patch, patch_to_source.inv(), cv::Size(pw, ph));
        auto local = request;
        local.bull_regions.clear();
        local.card_width_mm = bull.width_mm;
        local.card_height_mm = bull.height_mm;
        if (ring_support(patch, local) >= 0.5 || rings_support_registration(patch))
          ++registered_bulls;
        auto detected =
            detect_candidates_on_canonical(patch, local, patch_to_source, source.size());
        for (const auto& [name, value] : detected.diagnostics.to_metrics()) {
          const bool average = name.find("threshold") != std::string::npos ||
                               name.find("diameter_px") != std::string::npos;
          result.diagnostic_metrics[name] += average ? value / request.bull_regions.size() : value;
        }
        for (auto& candidate : detected.candidates) {
          candidate.id = "bull-" + std::to_string(index) + "-" + candidate.id;
          candidate.card_x_mm += bull.x_mm;
          candidate.card_y_mm += bull.y_mm;
          for (auto& center : candidate.suggested_card_centers) {
            center.x += bull.x_mm;
            center.y += bull.y_mm;
          }
          detection.candidates.push_back(std::move(candidate));
        }
      }
      result.diagnostic_metrics["registered_bulls"] = registered_bulls;
      result.diagnostic_metrics["bull_count"] = request.bull_regions.size();
      result.provenance.algorithm_versions["registration"] = "multi-bull-grid-v2";
      result.provenance.algorithm_versions["candidates"] = "bull-local-dual-zone-v1";
      if (!uses_manual_alignment &&
          registered_bulls < static_cast<int>(request.bull_regions.size() * 0.55)) {
        result.registration.status = RegistrationStatus::manual_alignment_required;
        result.status = AnalysisStatus::not_analyzed;
        result.warnings.push_back(
            {"registrationFailed",
             "Controleer de vier kaarthoeken: onvoldoende roosjes bevestigen de BR50-indeling."});
        return result;
      }
    }
    result.candidates = std::move(detection.candidates);
    if (request.bull_regions.empty())
      for (const auto& [name, value] : detection.diagnostics.to_metrics()) {
        result.diagnostic_metrics[name] = value;
      }
    if (result.candidates.empty()) {
      const auto raw = detection.diagnostics.raw_component_count;
      const auto weak = detection.diagnostics.rejected_weak_evidence_count;
      const auto geometry = detection.diagnostics.rejected_geometry_count;
      result.warnings.push_back(
          {"noCandidateImpacts",
           raw == 0
               ? "Geen lokale gatstructuren gevonden. Controleer uitlijning, "
                 "scherpte en belichting of plaats de treffers handmatig."
               : "Er werden beeldstructuren gevonden, maar geen ervan voldeed "
                 "als veilig treffer-voorstel. Controleer handmatig; "
                 "afgewezen op geometrie: " +
                     std::to_string(geometry) + ", zwak bewijs: " + std::to_string(weak) + "."});
    } else {
      result.warnings.push_back({"candidatesRequireReview",
                                 "Bevestig, verplaats of verwijder iedere "
                                 "voorgestelde treffer handmatig."});
    }
  } else {
    result.warnings.push_back(
        {"candidateDetectionDisabled", "Trefferdetectie is voor deze analyse uitgeschakeld."});
  }
  result.diagnostic_metrics["canonical_width_px"] = width;
  result.diagnostic_metrics["canonical_height_px"] = height;
  result.diagnostic_metrics["candidate_count"] = static_cast<double>(result.candidates.size());
  return result;
}

}  // namespace sc::vision
