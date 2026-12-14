# Copyright (C) 2026 Front Porch AI
# SPDX-License-Identifier: AGPL-3.0-or-later

set(FPAI_ZONOS3_BUNDLE_DIR "$ENV{FPAI_ZONOS3_BUNDLE_DIR}" CACHE PATH "Prebuilt ZONOS3 runtime directory")
set(default_zonos3 OFF)
if("$ENV{FPAI_BUILD_ZONOS3}" STREQUAL "ON" OR
   (CMAKE_BUILD_TYPE STREQUAL "Release" AND CMAKE_SYSTEM_PROCESSOR MATCHES "^(x86_64|amd64)$" AND "$ENV{CI}" STREQUAL "true"))
  set(default_zonos3 ON)
endif()
option(FPAI_BUILD_ZONOS3 "Build and install the pinned ZONOS3 runtime" ${default_zonos3})

set(zonos3_name "${CMAKE_SHARED_LIBRARY_PREFIX}fpai_zonos3${CMAKE_SHARED_LIBRARY_SUFFIX}")
if(FPAI_ZONOS3_BUNDLE_DIR)
  set(zonos3_bin "${FPAI_ZONOS3_BUNDLE_DIR}")
elseif(FPAI_BUILD_ZONOS3)
  set(zonos3_build "${CMAKE_BINARY_DIR}/zonos3")
  set(zonos3_bin "${zonos3_build}/bin")
  set(zonos3_generator -G "${CMAKE_GENERATOR}")
  if(CMAKE_GENERATOR_PLATFORM)
    list(APPEND zonos3_generator -A "${CMAKE_GENERATOR_PLATFORM}")
  endif()
  if(CMAKE_GENERATOR_TOOLSET)
    list(APPEND zonos3_generator -T "${CMAKE_GENERATOR_TOOLSET}")
  endif()
  set(zonos3_outputs "${zonos3_bin}/${zonos3_name}")
  foreach(notice audio-cpp ggml llamafile sentencepiece cJSON libyaml utf8proc miniaudio zonos3)
    list(APPEND zonos3_outputs "${zonos3_bin}/zonos3-notices/${notice}.txt")
  endforeach()
  file(GLOB zonos3_sources CONFIGURE_DEPENDS "${CMAKE_CURRENT_LIST_DIR}/*")
  add_custom_command(
    OUTPUT ${zonos3_outputs}
    COMMAND "${CMAKE_COMMAND}" -S "${CMAKE_CURRENT_LIST_DIR}" -B "${zonos3_build}"
      ${zonos3_generator} -DCMAKE_BUILD_TYPE=Release
    COMMAND "${CMAKE_COMMAND}" --build "${zonos3_build}" --config Release --target fpai_zonos3 --parallel 4
    DEPENDS ${zonos3_sources}
    VERBATIM)
  add_custom_target(fpai_zonos3_runtime DEPENDS ${zonos3_outputs})
  add_dependencies(${BINARY_NAME} fpai_zonos3_runtime)
endif()

if(zonos3_bin)
  if(NOT WIN32 AND FPAI_ZONOS3_BUNDLE_DIR AND EXISTS "${zonos3_bin}/libaudiocpp.so.0")
    # Preserve previously built Linux developer bundles with a separate soname.
    get_filename_component(zonos3_audiocpp "${zonos3_bin}/libaudiocpp.so.0" REALPATH)
    install(FILES "${zonos3_audiocpp}"
      DESTINATION "${INSTALL_BUNDLE_LIB_DIR}" RENAME libaudiocpp.so.0 COMPONENT Runtime)
  endif()
  install(FILES "${zonos3_bin}/${zonos3_name}" DESTINATION "${INSTALL_BUNDLE_LIB_DIR}" COMPONENT Runtime)
  install(DIRECTORY "${zonos3_bin}/zonos3-notices" DESTINATION "${INSTALL_BUNDLE_DATA_DIR}" COMPONENT Runtime)
endif()

include("${CMAKE_CURRENT_LIST_DIR}/../voice_creator/install.cmake")
