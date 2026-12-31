# Copyright (C) 2026 Front Porch AI
# SPDX-License-Identifier: AGPL-3.0-or-later
cmake_minimum_required(VERSION 3.20)
project(FrontPorchZonos3 LANGUAGES C CXX)

include(FetchContent)
find_package(Git REQUIRED)
find_package(Threads REQUIRED)

set(audio_rev 2d58fb251e4eb396f2b07f25c60d2fde16cd633c)
set(miniaudio_rev f40cf03f80cdb7e741d43e53b7e706e8c1394bcf)
set(steering_rev aaa1a9887046592759f950d60931141ff759a5ed)
set(bin "${CMAKE_BINARY_DIR}/bin")
set(notices "${bin}/zonos3-notices")
file(MAKE_DIRECTORY "${notices}")

function(zonos_download url path digest)
  if(EXISTS "${path}")
    file(SHA256 "${path}" actual)
    if(actual STREQUAL digest)
      return()
    endif()
  endif()
  # EXPECTED_HASH aborts configuration even on a transient HTTP error.
  # Retry transfers only. Never publish or retry an unverified payload.
  foreach(attempt RANGE 1 3)
    file(DOWNLOAD "${url}" "${path}.part" STATUS result
      TLS_VERIFY ON INACTIVITY_TIMEOUT 30 TIMEOUT 180)
    list(GET result 0 status)
    if(status EQUAL 0)
      file(SHA256 "${path}.part" actual)
      if(NOT actual STREQUAL digest)
        file(REMOVE "${path}.part")
        message(FATAL_ERROR "SHA256 mismatch for ${url}: expected ${digest}, got ${actual}")
      endif()
      file(RENAME "${path}.part" "${path}")
      return()
    endif()
    file(REMOVE "${path}.part")
    if(attempt LESS 3)
      message(STATUS "Retrying ${url} after download error: ${result}")
      execute_process(COMMAND "${CMAKE_COMMAND}" -E sleep ${attempt})
    endif()
  endforeach()
  message(FATAL_ERROR "Failed to download ${url} after 3 attempts: ${result}")
endfunction()

zonos_download("https://raw.githubusercontent.com/mackron/miniaudio/${miniaudio_rev}/miniaudio.h"
  "${CMAKE_BINARY_DIR}/miniaudio.h" 7e4f3f13c8fe66df2080ac3dd12a89193e3c2463cb7f067c798abd7331cd8ee6)
zonos_download("https://raw.githubusercontent.com/mackron/miniaudio/${miniaudio_rev}/LICENSE"
  "${notices}/miniaudio.txt" 457f1b500e0adf6bc059edddfa78a2f62012e7c3bb43476c20e0bd23b25ba0eb)
zonos_download("https://raw.githubusercontent.com/Zyphra/ZONOS3-Mini/${steering_rev}/LICENSE"
  "${notices}/zonos3.txt" 98216c34413fa17aeaaba8aeec41d157609b6b8f6c07cf6250239128cf616bb5)

if(POLICY CMP0135)
  cmake_policy(SET CMP0135 NEW)
endif()
# Static audio.cpp and ggml keep the app's FFI runtime self-contained on
# each OS and isolate it from other ggml users in the same process.
set(CMAKE_POLICY_VERSION_MINIMUM 3.10)
set(AUDIOCPP_BUILD_C_API ON CACHE BOOL "" FORCE)
set(AUDIOCPP_BUILD_C_API_STATIC ON CACHE BOOL "" FORCE)
set(AUDIOCPP_DEPLOYMENT_BUILD ON CACHE BOOL "" FORCE)
set(AUDIOCPP_MODEL_SET custom CACHE STRING "" FORCE)
set(AUDIOCPP_MODELS zonos3 CACHE STRING "" FORCE)
set(AUDIOCPP_ZONOS3_TEXTNORM OFF CACHE BOOL "" FORCE)
set(ENGINE_ENABLE_ANE OFF CACHE BOOL "" FORCE)
set(ENGINE_ENABLE_METAL OFF CACHE BOOL "" FORCE)
set(ENGINE_ENABLE_HIP OFF CACHE BOOL "" FORCE)
set(ENGINE_ENABLE_WEBGPU OFF CACHE BOOL "" FORCE)
set(ENGINE_ENABLE_SYCL OFF CACHE BOOL "" FORCE)
set(ENGINE_ENABLE_CUDA OFF CACHE BOOL "" FORCE)
set(ENGINE_ENABLE_VULKAN OFF CACHE BOOL "" FORCE)
set(ENGINE_ENABLE_NATIVE_CPU OFF CACHE BOOL "" FORCE)
set(ENGINE_ENABLE_CPU_ALL_VARIANTS OFF CACHE BOOL "" FORCE)
# AppleClang has no system OpenMP runtime. Avoid adding a private signing
# dependency there or a separate OpenMP redistributable on Windows.
if(APPLE OR WIN32 OR CMAKE_CXX_COMPILER_ID MATCHES "Clang")
  set(ENGINE_ENABLE_OPENMP OFF CACHE BOOL "" FORCE)
  set(GGML_OPENMP OFF CACHE BOOL "" FORCE)
endif()
# A changed or removed adapter patch must get a pristine extraction.
set(adapter_patches audio-cpp.patch no-debugger.patch utf8-paths.patch delivery.patch)
set(patch_set "${audio_rev}")
foreach(patch IN LISTS adapter_patches)
  set(patch_file "${CMAKE_CURRENT_SOURCE_DIR}/${patch}")
  set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${patch_file}")
  file(SHA256 "${patch_file}" patch_hash)
  string(APPEND patch_set ":${patch_hash}")
endforeach()
string(SHA256 source_key "${patch_set}")
# Keep the cache path short for Visual Studio builds in nested worktrees.
string(SUBSTRING "${source_key}" 0 16 source_suffix)
FetchContent_Declare(audiocpp
  SOURCE_DIR "${FETCHCONTENT_BASE_DIR}/src-${source_suffix}"
  URL "https://codeload.github.com/0xShug0/audio.cpp/tar.gz/${audio_rev}"
  URL_HASH SHA256=82c5ed6037c779ed472ba2a4e329de8172d6269d32166b2eda4c273e528eec52
  TLS_VERIFY ON)
FetchContent_GetProperties(audiocpp)
if(NOT audiocpp_POPULATED)
  # The runtime has its own output and install rules. Only our library
  # and notices are part of the Front Porch app bundle.
  if(POLICY CMP0169)
    cmake_policy(SET CMP0169 OLD)
  endif()
  FetchContent_Populate(audiocpp)
  execute_process(COMMAND "${CMAKE_COMMAND}" "-Dsource_dir=${audiocpp_SOURCE_DIR}"
    "-Dgit=${GIT_EXECUTABLE}" "-Dpatch_dir=${CMAKE_CURRENT_SOURCE_DIR}" "-Dpatches=${adapter_patches}"
    -P "${CMAKE_CURRENT_SOURCE_DIR}/patch-audiocpp.cmake" COMMAND_ERROR_IS_FATAL ANY)
  # audio.cpp stores its nested ggml path in the build cache as well.
  set(AUDIOCPP_GGML_SOURCE_DIR "${audiocpp_SOURCE_DIR}/external/ggml" CACHE PATH "" FORCE)
  add_subdirectory("${audiocpp_SOURCE_DIR}" "${audiocpp_BINARY_DIR}" EXCLUDE_FROM_ALL)
endif()

configure_file("${audiocpp_SOURCE_DIR}/LICENSE" "${notices}/audio-cpp.txt" COPYONLY)
configure_file("${audiocpp_SOURCE_DIR}/external/ggml/LICENSE" "${notices}/ggml.txt" COPYONLY)
# llama.cpp's vendored ggml includes a separately attributed llamafile kernel.
file(READ "${audiocpp_SOURCE_DIR}/external/ggml/src/ggml-cpu/llamafile/sgemm.cpp"
  llamafile_header LIMIT 4096)
string(REPLACE "\r\n" "\n" llamafile_header "${llamafile_header}")
string(FIND "${llamafile_header}" "\n\n" notice_end)
if(notice_end LESS 1)
  message(FATAL_ERROR "Missing llamafile license header")
endif()
string(SUBSTRING "${llamafile_header}" 0 ${notice_end} llamafile_notice)
if(NOT llamafile_notice MATCHES "^// Copyright 2024 Mozilla Foundation" OR
   NOT llamafile_notice MATCHES "// SOFTWARE[.]$")
  message(FATAL_ERROR "Incomplete llamafile license header")
endif()
file(WRITE "${notices}/llamafile.txt" "${llamafile_notice}\n")
configure_file("${audiocpp_SOURCE_DIR}/external/sentencepiece/LICENSE" "${notices}/sentencepiece.txt" COPYONLY)
configure_file("${audiocpp_SOURCE_DIR}/external/cJSON/LICENSE" "${notices}/cJSON.txt" COPYONLY)
configure_file("${audiocpp_SOURCE_DIR}/external/libyaml/License" "${notices}/libyaml.txt" COPYONLY)
configure_file("${audiocpp_SOURCE_DIR}/external/utf8proc/LICENSE.md" "${notices}/utf8proc.txt" COPYONLY)

add_library(zonos_core OBJECT zonos_native.cpp playback.cpp miniaudio_bridge.c)
set_target_properties(zonos_core PROPERTIES POSITION_INDEPENDENT_CODE ON
  C_VISIBILITY_PRESET hidden CXX_VISIBILITY_PRESET hidden VISIBILITY_INLINES_HIDDEN ON)
target_compile_features(zonos_core PUBLIC cxx_std_20)
target_include_directories(zonos_core PRIVATE "${CMAKE_BINARY_DIR}")
target_link_libraries(zonos_core PUBLIC audiocpp_static ggml-base Threads::Threads ${CMAKE_DL_LIBS})
if(APPLE)
  target_link_libraries(zonos_core PUBLIC "-framework CoreFoundation" "-framework CoreAudio" "-framework AudioToolbox")
endif()

add_library(fpai_zonos3 SHARED bridge.cpp)
target_link_libraries(fpai_zonos3 PRIVATE zonos_core)
set_target_properties(fpai_zonos3 PROPERTIES
  LIBRARY_OUTPUT_DIRECTORY "$<1:${bin}>" RUNTIME_OUTPUT_DIRECTORY "$<1:${bin}>"
  CXX_VISIBILITY_PRESET hidden VISIBILITY_INLINES_HIDDEN ON)
if(APPLE)
  enable_language(OBJCXX)
  set_source_files_properties(bridge.cpp PROPERTIES LANGUAGE OBJCXX)
  set_target_properties(fpai_zonos3 PROPERTIES OBJCXX_STANDARD 20 OBJCXX_STANDARD_REQUIRED ON)
  target_link_libraries(fpai_zonos3 PRIVATE "-framework Foundation")
  target_link_options(fpai_zonos3 PRIVATE "LINKER:-exported_symbols_list,${CMAKE_CURRENT_SOURCE_DIR}/exports.macos")
  set_property(TARGET fpai_zonos3 APPEND PROPERTY LINK_DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/exports.macos")
elseif(UNIX)
  target_link_options(fpai_zonos3 PRIVATE "LINKER:--version-script=${CMAKE_CURRENT_SOURCE_DIR}/exports.map")
  set_property(TARGET fpai_zonos3 APPEND PROPERTY LINK_DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/exports.map")
endif()

if(CMAKE_SYSTEM_NAME STREQUAL "Linux")
  add_executable(zonos3-probe EXCLUDE_FROM_ALL probe.cpp)
  target_include_directories(zonos3-probe PRIVATE "${CMAKE_BINARY_DIR}")
  target_link_libraries(zonos3-probe PRIVATE zonos_core)
  set_target_properties(zonos3-probe PROPERTIES RUNTIME_OUTPUT_DIRECTORY "${bin}")
endif()

add_executable(zonos3-smoke EXCLUDE_FROM_ALL smoke.cpp)
target_compile_features(zonos3-smoke PRIVATE cxx_std_20)
target_link_libraries(zonos3-smoke PRIVATE fpai_zonos3 Threads::Threads)
set_target_properties(zonos3-smoke PROPERTIES RUNTIME_OUTPUT_DIRECTORY "$<1:${bin}>"
  BUILD_WITH_INSTALL_RPATH ON)
if(APPLE)
  set_target_properties(zonos3-smoke PROPERTIES INSTALL_RPATH "@loader_path")
elseif(UNIX)
  set_target_properties(zonos3-smoke PROPERTIES INSTALL_RPATH "$ORIGIN")
elseif(MSVC)
  target_sources(zonos3-smoke PRIVATE "${PROJECT_SOURCE_DIR}/../../windows/runner/runner.exe.manifest")
endif()
