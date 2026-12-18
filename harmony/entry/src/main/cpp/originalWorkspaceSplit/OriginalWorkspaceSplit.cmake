# Include once after the app's existing rnoh_app target is linked to RNOH.
set(T3_ORIGINAL_WORKSPACE_SPLIT_DIR "${CMAKE_CURRENT_LIST_DIR}")
set(T3_ORIGINAL_WORKSPACE_SPLIT_GEN "${T3_ORIGINAL_WORKSPACE_SPLIT_DIR}/generated/react/renderer/components/t3_original_workspace_split")
target_sources(rnoh_app PRIVATE
  "${T3_ORIGINAL_WORKSPACE_SPLIT_DIR}/OriginalWorkspaceSplitPackage.cpp"
  "${T3_ORIGINAL_WORKSPACE_SPLIT_GEN}/Props.cpp"
  "${T3_ORIGINAL_WORKSPACE_SPLIT_GEN}/EventEmitters.cpp"
  "${T3_ORIGINAL_WORKSPACE_SPLIT_GEN}/ShadowNodes.cpp"
  "${T3_ORIGINAL_WORKSPACE_SPLIT_GEN}/States.cpp"
)
target_include_directories(rnoh_app PRIVATE "${T3_ORIGINAL_WORKSPACE_SPLIT_DIR}/generated")
