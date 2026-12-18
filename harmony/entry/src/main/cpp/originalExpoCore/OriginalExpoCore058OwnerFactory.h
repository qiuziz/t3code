#pragma once
#include "OriginalExpoCore058.h"
#include "RNOH/Package.h"
#include "RNOH/TaskExecutor/TaskExecutor.h"

namespace t3::harmony::original {

// PackageProvider may run before an RNInstance exists. Only the actual
// TurboModule factory requests this runtime authority, from the RN JS lane.
using OriginalExpoOwnerAcquire = std::function<std::shared_ptr<OriginalExpoRuntimeAuthority>(
    const rnoh::RNInstance::SafeWeak&, const rnoh::TaskExecutor::Shared&)>;

rnoh::Package::Shared makeOriginalExpoCore058Package(rnoh::Package::Context, OriginalExpoOwnerAcquire);

} // namespace t3::harmony::original
