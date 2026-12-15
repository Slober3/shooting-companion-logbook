#include "vision_core/vision_core.hpp"
#include <stdexcept>
namespace sc::vision {
std::string inspect_paper(const std::string&) {
  throw std::logic_error("OpenCV is required to inspect paper.");
}
}  // namespace sc::vision
