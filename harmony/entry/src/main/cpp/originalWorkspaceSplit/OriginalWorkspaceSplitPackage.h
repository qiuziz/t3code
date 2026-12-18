#pragma once
#include <memory>
#include "RNOH/Package.h"

namespace t3::harmony {
std::shared_ptr<rnoh::Package> makeOriginalWorkspaceSplitPackage(rnoh::Package::Context context);
}
