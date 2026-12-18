#pragma once
#include "OriginalReanimated048Package.h"

namespace t3::harmony::original {

// Only for the original renderer with the actual original RNGH provider and
// Reanimated MAIN motion module installed. Mismatched native packages fail.
[[nodiscard]] AcquireOriginalReanimated048Platform makeOriginalReanimated048AppPlatform();

} // namespace t3::harmony::original
