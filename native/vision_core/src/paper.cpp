#include "vision_core/vision_core.hpp"
#include <algorithm>
#include <cmath>
#include <opencv2/imgcodecs.hpp>
#include <opencv2/imgproc.hpp>
#include <sstream>
#include <stdexcept>
#include <vector>

namespace sc::vision {
namespace {
constexpr double pi = 3.141592653589793;
struct Disk {
  cv::Point2f center;
  float radius;
};

// This pass inspects only print, framing and light. It never uses a gauge.
// On BR50 the repeated printed annuli are smaller and similarly sized, also
// on a rotated page. Do not equate any detected circle with a scored mark.
int repeated_disks(const cv::Mat& gray) {
  cv::Mat binary;
  cv::adaptiveThreshold(gray, binary, 255, cv::ADAPTIVE_THRESH_GAUSSIAN_C, cv::THRESH_BINARY_INV,
                        61, 23);
  std::vector<std::vector<cv::Point>> contours;
  cv::findContours(binary, contours, cv::RETR_LIST, cv::CHAIN_APPROX_SIMPLE);
  std::vector<Disk> disks;
  const auto side = std::min(gray.cols, gray.rows);
  for (const auto& points : contours) {
    const auto box = cv::boundingRect(points);
    if (box.width < side * .026 || box.height < side * .026 || box.width > side * .33 ||
        box.height > side * .33 || points.size() < 8)
      continue;
    const auto area = std::abs(cv::contourArea(points));
    const auto length = cv::arcLength(points, true);
    if (area < .59 * box.area() || area > .91 * box.area() || 4 * pi * area < .58 * length * length)
      continue;
    const auto ellipse = cv::fitEllipse(points);
    if (std::min(ellipse.size.width, ellipse.size.height) <
        .60 * std::max(ellipse.size.width, ellipse.size.height))
      continue;
    disks.push_back({ellipse.center, (ellipse.size.width + ellipse.size.height) * .25f});
    if (disks.size() > 600) break;
  }
  std::sort(disks.begin(), disks.end(), [](Disk a, Disk b) { return a.radius > b.radius; });
  int most = 0;
  for (size_t i = 0; i < disks.size(); ++i) {
    if (i > 0 && disks[i].radius > disks[i - 1].radius * .99f && i % 5 != 0) continue;
    std::vector<cv::Point2f> seen;
    const double r = disks[i].radius;
    for (const auto& disk : disks) {
      if (disk.radius > 1.16 * r || disk.radius < .74 * r) continue;
      if (std::none_of(seen.begin(), seen.end(), [&](cv::Point2f other) {
            return cv::norm(other - disk.center) < 1.6 * r;
          })) {
        seen.push_back(disk.center);
      }
    }
    most = std::max(most, static_cast<int>(seen.size()));
    if (most >= 25) break;
  }
  return most;
}

bool clip_light(const cv::Mat& img) {
  cv::Mat high;
  cv::threshold(img, high, 249, 255, cv::THRESH_BINARY);
  std::vector<std::vector<cv::Point>> contours;
  cv::findContours(high, contours, cv::RETR_LIST, cv::CHAIN_APPROX_SIMPLE);
  for (const auto& c : contours) {
    const auto area = std::abs(cv::contourArea(c));
    if (area < img.total() * .003 || area > img.total() * .21) continue;
    const auto box = cv::boundingRect(c);
    if (area < .4 * box.area()) continue;
    const int delta = std::max(8, std::min(box.width, box.height) / 3);
    const auto region = (box + cv::Size(2 * delta, 2 * delta) - cv::Point(delta, delta)) &
                        cv::Rect(0, 0, img.cols, img.rows);
    if (cv::mean(img(region))[0] < 221) return true;
  }
  return false;
}

// A large dark disk surrounded by concentric print supports a suggested
// single-circle profile. Its diameter alone cannot prove the paper size.
struct CircularDesign {
  double radius = 0;
  double precision = 0;
  double rapid = 0;
  bool cropped = false;
};

double line_strength(const cv::Mat& gray, const cv::RotatedRect& ellipse, double fraction,
                     int polarity) {
  const double angle = ellipse.angle * pi / 180;
  const auto a = ellipse.size.width * .5, b = ellipse.size.height * .5;
  int votes = 0, usable = 0;
  for (int n = 0; n < 96; n++) {
    const double theta = n * 2 * pi / 96;
    const auto dx = std::cos(theta) * a * std::cos(angle) - std::sin(theta) * b * std::sin(angle);
    const auto dy = std::sin(theta) * b * std::cos(angle) + std::cos(theta) * a * std::sin(angle);
    auto sample = [&](int pixel) {
      const auto x =
          static_cast<int>(std::round(ellipse.center.x + dx * (fraction + pixel / std::max(a, b))));
      const auto y =
          static_cast<int>(std::round(ellipse.center.y + dy * (fraction + pixel / std::max(a, b))));
      return x < 0 || y < 0 || x >= gray.cols || y >= gray.rows
                 ? -1
                 : static_cast<int>(gray.at<unsigned char>(y, x));
    };
    bool hit = false;
    const int tolerance = fraction < 1
                              ? std::clamp(cvRound(std::max(a, b) * .018), 2, 6)
                              : std::clamp(cvRound(std::max(a, b) * fraction * .050), 3, 15);
    if (sample(0) < 0) continue;
    ++usable;
    for (int k = -tolerance; k <= tolerance; k++) {
      const int mid = sample(k), lo = sample(k - 3), hi = sample(k + 3);
      if (mid < 0 || lo < 0 || hi < 0) continue;
      if (polarity * (mid - lo) > 8 && polarity * (mid - hi) > 8) {
        hit = true;
        break;
      }
    }
    if (hit) ++votes;
  }
  return usable < 24 ? 0 : static_cast<double>(votes) / usable;
}

CircularDesign single_disk(const cv::Mat& gray) {
  CircularDesign best;
  const double side = std::min(gray.cols, gray.rows);
  double best_score = 0;
  for (const auto level : {85, 115, 145}) {
    cv::Mat binary;
    cv::threshold(gray, binary, level, 255, cv::THRESH_BINARY_INV);
    cv::morphologyEx(binary, binary, cv::MORPH_CLOSE,
                     cv::getStructuringElement(cv::MORPH_ELLIPSE, {9, 9}));
    std::vector<std::vector<cv::Point>> shapes;
    cv::findContours(binary, shapes, cv::RETR_LIST, cv::CHAIN_APPROX_SIMPLE);
    for (const auto& contour : shapes) {
      auto box = cv::boundingRect(contour);
      if (box.width < side * .16 || box.height < side * .16 || contour.size() < 16) continue;
      const double area = std::abs(cv::contourArea(contour));
      if (area < box.area() * .56 || area > box.area() * .91) continue;
      const auto e = cv::fitEllipse(contour);
      const auto r = (e.size.width + e.size.height) * .25;
      if (std::min(e.size.height, e.size.width) < .62 * std::max(e.size.height, e.size.width) ||
          r < .08 * side || r > side * .59)
        continue;
      const auto middle = cv::Point2f(gray.cols * .5f, gray.rows * .5f);
      if (cv::norm(e.center - middle) > .38 * std::max(gray.cols, gray.rows)) continue;
      double precision = 0, rapid = 0;
      for (const double f : {1.25, 1.5, 1.75, 2., 2.25, 2.5})
        precision += line_strength(gray, e, f, -1) / 10;
      for (const double f : {.25, .5, .75}) precision += line_strength(gray, e, f, 1) * (.4 / 3.);
      for (const double f : {.2, .36, .52, .68, .84}) rapid += line_strength(gray, e, f, 1) / 5;
      const double score = std::max(precision, rapid);
      if (score > best_score) {
        best_score = score;
        const double factor = precision > rapid ? 2.54 : 1.04;
        best = {r, precision, rapid,
                std::min(e.center.x, gray.cols - e.center.x) < box.width * .5 * factor ||
                    std::min(e.center.y, gray.rows - e.center.y) < box.height * .5 * factor};
      }
    }
  }
  return best;
}
}  // namespace

std::string inspect_paper(const std::string& path) {
  cv::Mat source = cv::imread(path, cv::IMREAD_COLOR);
  if (source.empty()) throw std::runtime_error("Unreadable paper");
  const auto long_side = std::max(source.cols, source.rows);
  const auto ratio = std::min(1.0, 1100.0 / long_side);
  cv::Mat img;
  cv::resize(source, img, {}, ratio, ratio, cv::INTER_AREA);
  source.release();
  cv::Mat gray, hsv;
  cv::cvtColor(img, gray, cv::COLOR_BGR2GRAY);
  cv::cvtColor(img, hsv, cv::COLOR_BGR2HSV);
  const int count = repeated_disks(gray);
  const auto single = count < 13 ? single_disk(gray) : CircularDesign{};
  std::string profile;
  if (count >= 13)
    profile = "br50";
  else if (single.precision > .27 && single.precision > single.rapid + .05)
    profile = "precision";
  else if (single.rapid > .45 && single.rapid > single.precision + .16 &&
           single.radius > .19 * std::min(gray.cols, gray.rows))
    profile = "rapid";
  cv::Mat gradient;
  cv::Laplacian(gray, gradient, CV_32F);
  cv::Scalar mean, sd;
  cv::meanStdDev(gradient, mean, sd);
  const auto sharpness = sd[0] * sd[0];
  const auto bright = cv::countNonZero(gray > 251) / static_cast<double>(gray.total());
  cv::Mat saturated;
  cv::inRange(hsv, cv::Scalar(0, 120, 105), cv::Scalar(180, 255, 255), saturated);
  const auto box = cv::Rect(gray.cols / 4, gray.rows / 4, gray.cols / 2, gray.rows / 2);
  const double colored = static_cast<double>(cv::countNonZero(saturated(box))) / box.area();
  std::vector<std::string> flags;
  if (profile.empty()) flags.push_back("unknown");
  if (single.cropped) flags.push_back("edges");
  if (sharpness < 18) flags.push_back("blur");
  if (long_side < 1200) flags.push_back("small");
  if (bright > .22 && profile.empty()) flags.push_back("bright");
  if (clip_light(gray)) flags.push_back("glare");
  if (colored > .012) flags.push_back("color");
  if (profile == "br50" && gray.rows > gray.cols) flags.push_back("turn");
  std::ostringstream result;
  result << "{\"version\":1,\"profile\":\"" << profile << "\",\"repeated\":" << count
         << ",\"radius\":" << single.radius << ",\"precision\":" << single.precision
         << ",\"rapid\":" << single.rapid << ",\"sharpness\":" << sharpness << ",\"flags\":[";
  for (size_t i = 0; i < flags.size(); ++i) {
    if (i) result << ',';
    result << '"' << flags[i] << '"';
  }
  result << "]}";
  return result.str();
}
}  // namespace sc::vision
