# Copyright (C) 2026 Front Porch AI
# SPDX-License-Identifier: AGPL-3.0-or-later

set(FPAI_ZONOS3_BUNDLE_DIR "$ENV{FPAI_ZONOS3_BUNDLE_DIR}" CACHE PATH "Prebuilt ZONOS3 runtime directory")
set(default_zonos3 OFF)
if(CMAKE_BUILD_TYPE STREQUAL "Release" AND CMAKE_SYSTEM_PROCESSOR MATCHES "^(x86_64|amd64)$" AND "$ENV{CI}" STREQUAL "true")
  set(default_zonos3 ON)
endif()
option(FPAI_BUILD_ZONOS3 "Build and install the pinned ZONOS3 runtime" ${default_zonos3})

if(FPAI_ZONOS3_BUNDLE_DIR)
  set(zonos3_bin "${FPAI_ZONOS3_BUNDLE_DIR}")
  get_filename_component(zonos3_audiocpp "${zonos3_bin}/libaudiocpp.so.0" REALPATH)
elseif(FPAI_BUILD_ZONOS3)
  set(zonos3_build "${CMAKE_BINARY_DIR}/zonos3")
  set(zonos3_bin "${zonos3_build}/bin")
  set(zonos3_audiocpp "${zonos3_bin}/libaudiocpp.so.0.1.0")
  add_custom_command(
    OUTPUT "${zonos3_bin}/libfpai_zonos3.so" "${zonos3_audiocpp}" "${zonos3_bin}/zonos3-notices/zonos3.txt"
    COMMAND bash "${CMAKE_CURRENT_LIST_DIR}/build-probe.sh" "${zonos3_build}"
    DEPENDS
      "${CMAKE_CURRENT_LIST_DIR}/build-probe.sh"
      "${CMAKE_CURRENT_LIST_DIR}/audio-cpp.patch"
      "${CMAKE_CURRENT_LIST_DIR}/no-debugger.patch"
      "${CMAKE_CURRENT_LIST_DIR}/bridge.cpp"
      "${CMAKE_CURRENT_LIST_DIR}/exports.map"
      "${CMAKE_CURRENT_LIST_DIR}/zonos_native.cpp"
      "${CMAKE_CURRENT_LIST_DIR}/zonos_native.h"
      "${CMAKE_CURRENT_LIST_DIR}/miniaudio_bridge.c"
      "${CMAKE_CURRENT_LIST_DIR}/playback.cpp"
      "${CMAKE_CURRENT_LIST_DIR}/probe.cpp"
    VERBATIM)
  add_custom_target(fpai_zonos3_runtime DEPENDS
    "${zonos3_bin}/libfpai_zonos3.so" "${zonos3_audiocpp}" "${zonos3_bin}/zonos3-notices/zonos3.txt")
  add_dependencies(${BINARY_NAME} fpai_zonos3_runtime)
endif()

if(zonos3_bin)
  install(FILES "${zonos3_audiocpp}"
    DESTINATION "${INSTALL_BUNDLE_LIB_DIR}" RENAME libaudiocpp.so.0 COMPONENT Runtime)
  install(FILES "${zonos3_bin}/libfpai_zonos3.so"
    DESTINATION "${INSTALL_BUNDLE_LIB_DIR}" COMPONENT Runtime)
  install(DIRECTORY "${zonos3_bin}/zonos3-notices"
    DESTINATION "${INSTALL_BUNDLE_DATA_DIR}" COMPONENT Runtime)
endif()
