# Exactly the locked 58.1 C++ implementation; no Swift/Kotlin, Web, or another JS runtime.
set(T3_EXPO058_DIR "${CMAKE_CURRENT_LIST_DIR}")
target_include_directories(rnoh_app PRIVATE "${T3_EXPO058_DIR}" "${T3_EXPO058_DIR}/vendor058" "${T3_EXPO058_DIR}/vendor058/JSI")
target_sources(rnoh_app PRIVATE
 "${T3_EXPO058_DIR}/OriginalExpoCore058Package.cpp"
 "${T3_EXPO058_DIR}/OriginalExpoCore058Owner.cpp"
 "${T3_EXPO058_DIR}/OriginalExpoLinkingPackage.cpp"
 "${T3_EXPO058_DIR}/vendor058/EventEmitter.cpp"
 "${T3_EXPO058_DIR}/vendor058/NativeModule.cpp"
 "${T3_EXPO058_DIR}/vendor058/SharedObject.cpp"
 "${T3_EXPO058_DIR}/vendor058/SharedRef.cpp"
 "${T3_EXPO058_DIR}/vendor058/LazyObject.cpp"
 "${T3_EXPO058_DIR}/vendor058/JSI/JSIUtils.cpp"
 "${T3_EXPO058_DIR}/vendor058/JSI/ObjectDeallocator.cpp")
target_link_libraries(rnoh_app PRIVATE ohcrypto)
