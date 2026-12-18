#pragma once

#include "RNOH/Package.h"

namespace t3::harmony::rngh3 {

// Detached provider for qualified integration only. It contains TurboModule
// wiring; it does not claim Fabric 3.5 detector/button or original App readiness.
// No call is added to the regular package list.
std::shared_ptr<rnoh::Package> makeOriginalRNGH35ModulePackage(rnoh::Package::Context ctx);

} // namespace t3::harmony::rngh3
