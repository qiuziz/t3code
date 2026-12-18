# Compile this exact original v5 header registration beside the compact stack.
set(T3_ORIGINAL_WORKSPACE_HEADER_DIR "${CMAKE_CURRENT_LIST_DIR}")
set(T3_ORIGINAL_WORKSPACE_HEADER_GEN "${T3_ORIGINAL_WORKSPACE_HEADER_DIR}/generated/react/renderer/components/t3_original_workspace_header")
target_sources(rnoh_app PRIVATE
  "${T3_ORIGINAL_WORKSPACE_HEADER_DIR}/OriginalWorkspaceHeaderPackage.cpp"
  "${T3_ORIGINAL_WORKSPACE_HEADER_GEN}/Props.cpp"
  "${T3_ORIGINAL_WORKSPACE_HEADER_GEN}/EventEmitters.cpp"
  "${T3_ORIGINAL_WORKSPACE_HEADER_GEN}/ShadowNodes.cpp"
  "${T3_ORIGINAL_WORKSPACE_HEADER_GEN}/States.cpp"
)
target_include_directories(rnoh_app PRIVATE "${T3_ORIGINAL_WORKSPACE_HEADER_DIR}/generated")
