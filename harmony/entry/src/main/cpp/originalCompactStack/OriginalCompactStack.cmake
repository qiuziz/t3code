# Consume once, from the application's C++ CMakeLists after target rnoh_app is
# declared and linked to its already pinned rnoh target. No global library alias.
set(T3_ORIGINAL_COMPACT_STACK_DIR "${CMAKE_CURRENT_LIST_DIR}")
target_sources(rnoh_app PRIVATE
  "${T3_ORIGINAL_COMPACT_STACK_DIR}/OriginalCompactStackPackage.cpp"
  "${T3_ORIGINAL_COMPACT_STACK_DIR}/generated/react/renderer/components/t3_original_compact_screens/Props.cpp"
  "${T3_ORIGINAL_COMPACT_STACK_DIR}/generated/react/renderer/components/t3_original_compact_screens/EventEmitters.cpp"
)
target_include_directories(rnoh_app PRIVATE "${T3_ORIGINAL_COMPACT_STACK_DIR}/generated")
