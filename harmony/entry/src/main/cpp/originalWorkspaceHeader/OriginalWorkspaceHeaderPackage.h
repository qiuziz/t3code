#pragma once
#include "RNOH/Package.h"
#include <memory>
namespace t3::harmony {
std::shared_ptr<rnoh::Package> makeOriginalWorkspaceHeaderPackage(rnoh::Package::Context context);
}
