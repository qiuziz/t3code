# Include once, only for the original RN App's RNOH package set.
set(T3_ORIGINAL_LEGACY_ENVELOPE_DIR "${CMAKE_CURRENT_LIST_DIR}")
set(T3_ORIGINAL_LEGACY_ENVELOPE_GEN "${T3_ORIGINAL_LEGACY_ENVELOPE_DIR}/generated/react/renderer/components/t3_original_legacy_envelope")
target_sources(rnoh_app PRIVATE
  "${T3_ORIGINAL_LEGACY_ENVELOPE_DIR}/OriginalLegacyEnvelopePackage.cpp"
  "${T3_ORIGINAL_LEGACY_ENVELOPE_GEN}/Props.cpp"
  "${T3_ORIGINAL_LEGACY_ENVELOPE_GEN}/EventEmitters.cpp"
  "${T3_ORIGINAL_LEGACY_ENVELOPE_GEN}/ShadowNodes.cpp"
  "${T3_ORIGINAL_LEGACY_ENVELOPE_GEN}/States.cpp"
)
target_include_directories(rnoh_app PRIVATE "${T3_ORIGINAL_LEGACY_ENVELOPE_DIR}/generated")
