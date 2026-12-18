#pragma once

#include "RNOH/Package.h"
#include <memory>

namespace t3::harmony {
// Native-only package factory. Not registered by the existing application.
std::shared_ptr<rnoh::Package> makeOriginalSafeAreaFabricPackage(rnoh::Package::Context context);
}  // namespace t3::harmony
