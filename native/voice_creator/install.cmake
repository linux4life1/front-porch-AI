# Copyright (C) 2026 Front Porch AI
# SPDX-License-Identifier: AGPL-3.0-or-later

set(FPAI_VOICE_CREATOR_BUNDLE_DIR "$ENV{FPAI_VOICE_CREATOR_BUNDLE_DIR}" CACHE PATH "Prebuilt voice creator runtime directory")
option(FPAI_BUILD_VOICE_CREATOR "Build and install the optional CPU voice creator" ${FPAI_BUILD_ZONOS3})
if("$ENV{FPAI_BUILD_VOICE_CREATOR}" STREQUAL "ON")
  set(FPAI_BUILD_VOICE_CREATOR ON)
endif()

set(creator_worker "fpai_voice_creator${CMAKE_EXECUTABLE_SUFFIX}")
if(FPAI_VOICE_CREATOR_BUNDLE_DIR)
  set(creator_bin "${FPAI_VOICE_CREATOR_BUNDLE_DIR}")
elseif(FPAI_BUILD_VOICE_CREATOR AND CMAKE_SYSTEM_PROCESSOR MATCHES "^(x86_64|amd64|AMD64)$")
  set(creator_build "${CMAKE_BINARY_DIR}/voice-creator")
  set(creator_bin "${creator_build}/bin")
  set(creator_generator -G "${CMAKE_GENERATOR}")
  if(CMAKE_GENERATOR_PLATFORM)
    list(APPEND creator_generator -A "${CMAKE_GENERATOR_PLATFORM}")
  endif()
  if(CMAKE_GENERATOR_TOOLSET)
    list(APPEND creator_generator -T "${CMAKE_GENERATOR_TOOLSET}")
  endif()
  add_custom_command(
    OUTPUT "${creator_bin}/${creator_worker}" "${creator_bin}/voice-creator-notices/audio-cpp.txt"
    COMMAND "${CMAKE_COMMAND}" -S "${CMAKE_CURRENT_LIST_DIR}" -B "${creator_build}"
      ${creator_generator} -DCMAKE_BUILD_TYPE=Release
    COMMAND "${CMAKE_COMMAND}" --build "${creator_build}" --config Release --target fpai_voice_creator --parallel 4
    DEPENDS "${CMAKE_CURRENT_LIST_DIR}/CMakeLists.txt" "${CMAKE_CURRENT_LIST_DIR}/worker.cpp"
    VERBATIM)
  add_custom_target(fpai_voice_creator_runtime DEPENDS "${creator_bin}/${creator_worker}")
  add_dependencies(${BINARY_NAME} fpai_voice_creator_runtime)
endif()

if(creator_bin)
  install(PROGRAMS "${creator_bin}/${creator_worker}" DESTINATION "${INSTALL_BUNDLE_LIB_DIR}" COMPONENT Runtime)
  install(DIRECTORY "${creator_bin}/voice-creator-notices" DESTINATION "${INSTALL_BUNDLE_DATA_DIR}" COMPONENT Runtime)
endif()
