# Include with the gated, original RNOH app's package list.
set(T3_ORIGINAL_SIDEBAR_DOCK_DIR "${CMAKE_CURRENT_LIST_DIR}")
set(T3_ORIGINAL_SIDEBAR_DOCK_GEN "${T3_ORIGINAL_SIDEBAR_DOCK_DIR}/generated/react/renderer/components/t3_original_sidebar_dock")
target_sources(rnoh_app PRIVATE
  "${T3_ORIGINAL_SIDEBAR_DOCK_DIR}/OriginalSidebarDockPackage.cpp"
  "${T3_ORIGINAL_SIDEBAR_DOCK_GEN}/Props.cpp"
  "${T3_ORIGINAL_SIDEBAR_DOCK_GEN}/EventEmitters.cpp"
  "${T3_ORIGINAL_SIDEBAR_DOCK_GEN}/ShadowNodes.cpp"
  "${T3_ORIGINAL_SIDEBAR_DOCK_GEN}/States.cpp"
)
target_include_directories(rnoh_app PRIVATE "${T3_ORIGINAL_SIDEBAR_DOCK_DIR}/generated")
