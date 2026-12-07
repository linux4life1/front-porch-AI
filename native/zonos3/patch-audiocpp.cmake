# Copyright (C) 2026 Front Porch AI
# SPDX-License-Identifier: AGPL-3.0-or-later
get_filename_component(ceiling "${source_dir}" DIRECTORY)
set(ENV{GIT_CEILING_DIRECTORIES} "${ceiling}")
foreach(patch audio-cpp.patch no-debugger.patch utf8-paths.patch)
  execute_process(COMMAND "${git}" apply --check --reverse "${patch_dir}/${patch}"
    WORKING_DIRECTORY "${source_dir}" RESULT_VARIABLE patched OUTPUT_QUIET ERROR_QUIET)
  if(NOT patched EQUAL 0)
    execute_process(COMMAND "${git}" apply "${patch_dir}/${patch}" WORKING_DIRECTORY "${source_dir}" COMMAND_ERROR_IS_FATAL ANY)
  endif()
endforeach()
