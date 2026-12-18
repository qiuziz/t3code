# Link only into the isolated RNOH .88 original-renderer host target.
add_library(t3_original_keyboard STATIC
    OriginalKeyboardPackage.cpp
    RNKeyboardController.cpp
    KeyboardControllerViewComponentInstance.cpp
    ViewHierarchyNavigator.cpp
    EventEmitters.cpp)
set_target_properties(t3_original_keyboard PROPERTIES POSITION_INDEPENDENT_CODE ON)
target_include_directories(t3_original_keyboard PUBLIC "${CMAKE_CURRENT_SOURCE_DIR}")
target_link_libraries(t3_original_keyboard PUBLIC rnoh libace_ndk.z.so)
target_compile_features(t3_original_keyboard PRIVATE cxx_std_20)
