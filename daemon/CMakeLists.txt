cmake_minimum_required(VERSION 3.25)
project(GamePilotDaemon LANGUAGES C CXX)

set(CMAKE_CXX_STANDARD 23)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)
set(CMAKE_EXPORT_COMPILE_COMMANDS ON)

# Compile through ccache when it is installed and no launcher was given. base_dir
# is the repo root, so worktrees share cache entries. Arduino-Source's own
# PA_USE_CCACHE is forced off below: it would conflict with this launcher.
if(NOT CMAKE_CXX_COMPILER_LAUNCHER AND NOT MSVC)
  find_program(GAMEPILOT_CCACHE ccache)
  if(GAMEPILOT_CCACHE)
    cmake_path(GET CMAKE_CURRENT_SOURCE_DIR PARENT_PATH _gamepilot_root)
    execute_process(COMMAND "${GAMEPILOT_CCACHE}" --version
                    OUTPUT_VARIABLE _gamepilot_ccache_version ERROR_QUIET)
    string(REGEX MATCH "version ([0-9]+\\.[0-9]+)" _ "${_gamepilot_ccache_version}")
    set(_gamepilot_launcher "${GAMEPILOT_CCACHE}")
    # ccache 4.8+ takes settings on its command line.
    if(CMAKE_MATCH_1 VERSION_GREATER_EQUAL 4.8)
      list(APPEND _gamepilot_launcher "base_dir=${_gamepilot_root}")
    endif()
    message(STATUS "Using ccache: ${_gamepilot_launcher}")
    set(CMAKE_C_COMPILER_LAUNCHER ${_gamepilot_launcher})
    set(CMAKE_CXX_COMPILER_LAUNCHER ${_gamepilot_launcher})
    set(CMAKE_OBJCXX_COMPILER_LAUNCHER ${_gamepilot_launcher})
  endif()
endif()

set(THREADS_PREFER_PTHREAD_FLAG ON)
find_package(Threads REQUIRED)
# OpenCV 4.10 is the oldest Arduino-Source builds against (its Linux CI, Ubuntu
# 26.04's libopencv-dev); its Windows and macOS builds use 4.12.0 and Homebrew's
# opencv@4. Keep this floor and the versions in .github/workflows/daemon.yml,
# release.yml and dev/ci/install_opencv_macos.sh in line with the Arduino-Source we
# pin: check it again whenever either side bumps (docs/getting-started.md, "OpenCV
# version").
find_package(OpenCV 4.10 REQUIRED COMPONENTS core imgproc imgcodecs videoio dnn)
# core.keyframe_match@1 uses SIFT and estimateAffinePartial2D: features2d and
# calib3d in OpenCV 4, renamed features and geometry in OpenCV 5 (whose
# features2d.hpp and calib3d.hpp headers still include them). pixel_shifts uses
# video's optical flow.
if(OpenCV_VERSION_MAJOR GREATER_EQUAL 5)
  find_package(OpenCV REQUIRED COMPONENTS core imgproc imgcodecs videoio
                                          video features geometry dnn)
else()
  find_package(OpenCV REQUIRED COMPONENTS core imgproc imgcodecs videoio
                                          video features2d calib3d dnn)
endif()

# CoreLib, through Arduino-Source's own cmake files. SourceFiles.cmake globs paths
# relative to SerialPrograms/, so the folder is added as a subdirectory with
# PA_CORE_ONLY on (it then includes only SourceFiles.cmake and CoreLib.cmake).
set(PA_SERIAL_PROGRAMS_DIR
    "${CMAKE_CURRENT_SOURCE_DIR}/../third_party/Arduino-Source/SerialPrograms")
cmake_path(NORMAL_PATH PA_SERIAL_PROGRAMS_DIR)
set(PA_CORE_ONLY ON CACHE BOOL "" FORCE)
set(COMMAND_LINE_EXE OFF CACHE BOOL "" FORCE)
set(PA_PYTHON_BINDINGS OFF CACHE BOOL "" FORCE)
set(PA_ASSEMBLY_LISTINGS OFF CACHE BOOL "" FORCE)
set(PA_USE_CCACHE OFF CACHE BOOL "" FORCE)
add_subdirectory("${PA_SERIAL_PROGRAMS_DIR}" "${CMAKE_BINARY_DIR}/pa_core" EXCLUDE_FROM_ALL)
# CoreLib's headers are third-party code here: keep our strict warnings off them.
set_target_properties(CoreLib PROPERTIES SYSTEM TRUE)

function(gamepilot_warnings target)
  if(MSVC)
    target_compile_options(${target} PRIVATE /W4 /WX /utf-8 /external:W0
                                             /external:anglebrackets)
  else()
    target_compile_options(${target} PRIVATE -Wall -Wextra -Wpedantic -Wshadow
                                             -Wconversion -Werror)
  endif()
endfunction()

# The watch page and the hub's, compiled in as bytes: the daemon serves them
# as they are.
function(embed_page page function header)
  add_custom_command(
    OUTPUT "${CMAKE_CURRENT_BINARY_DIR}/${function}.cpp"
    COMMAND ${CMAKE_COMMAND} -DINPUT=${CMAKE_CURRENT_SOURCE_DIR}/watch/page/${page}
            -DOUTPUT=${CMAKE_CURRENT_BINARY_DIR}/${function}.cpp
            -DFUNCTION=${function} -DHEADER=${header}
            -P "${CMAKE_CURRENT_SOURCE_DIR}/cmake/embed_watch_page.cmake"
    DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/watch/page/${page}"
            "${CMAKE_CURRENT_SOURCE_DIR}/cmake/embed_watch_page.cmake"
    VERBATIM)
endfunction()
embed_page(watch.html watch_page watch_server.h)
embed_page(run.html run_page watch_hub.h)

# The pages' scripts and styles, compiled in the same way into one lookup
# (watch_assets.h), each served beside the page that loads it.
set(WATCH_ASSETS
  run.css run_record.js run_plan.js run_log.js run_frames.js run_probes.js
  run.js
  watch.css watch_state.js watch_frame.js watch_plan.js watch_run.js
  watch_log.js watch_health.js watch_events.js watch_sidebar.js
  watch_keepawake.js watch_manual.js watch.js watch_view.js watch_view.css)
list(TRANSFORM WATCH_ASSETS PREPEND "${CMAKE_CURRENT_SOURCE_DIR}/watch/page/"
     OUTPUT_VARIABLE WATCH_ASSET_FILES)
string(REPLACE ";" "," WATCH_ASSET_NAMES "${WATCH_ASSETS}")
add_custom_command(
  OUTPUT "${CMAKE_CURRENT_BINARY_DIR}/watch_assets.cpp"
  COMMAND ${CMAKE_COMMAND} -DDIR=${CMAKE_CURRENT_SOURCE_DIR}/watch/page
          -DNAMES=${WATCH_ASSET_NAMES}
          -DOUTPUT=${CMAKE_CURRENT_BINARY_DIR}/watch_assets.cpp
          -P "${CMAKE_CURRENT_SOURCE_DIR}/cmake/embed_watch_assets.cmake"
  DEPENDS ${WATCH_ASSET_FILES}
          "${CMAKE_CURRENT_SOURCE_DIR}/cmake/embed_watch_assets.cmake"
  VERBATIM)

add_library(gamepilot_core STATIC
  "${CMAKE_CURRENT_BINARY_DIR}/watch_page.cpp"
  "${CMAKE_CURRENT_BINARY_DIR}/run_page.cpp"
  "${CMAKE_CURRENT_BINARY_DIR}/watch_assets.cpp"
  src/base64.cpp
  src/blob_find.cpp
  src/board_session.cpp
  src/camera_place.cpp
  src/capture_device.cpp
  src/cli_flags.cpp
  src/fake_switch.cpp
  src/frame_stream.cpp
  src/frame_ring.cpp
  src/gzip_reader.cpp
  src/http.cpp
  src/input_lease.cpp
  src/input_record.cpp
  src/keep_awake.cpp
  src/keyframe_match.cpp
  src/live_schedule.cpp
  src/log_tail.cpp
  src/mask_patches.cpp
  src/mgba_backend.cpp
  src/net.cpp
  src/ocr.cpp
  src/onnx_input_shape.cpp
  src/point_map_store.cpp
  src/press_latency.cpp
  src/pixel_shifts.cpp
  src/pixel_shifts_probe.cpp
  src/probe_evaluation.cpp
  src/probes.cpp
  src/read_thread.cpp
  src/rpc.cpp
  src/run_history.cpp
  src/run_journal.cpp
  src/run_scope.cpp
  src/schedule.cpp
  src/sent_results.cpp
  src/server.cpp
  src/holder_watch.cpp
  src/stop_grace.cpp
  src/switch_backend.cpp
  src/switch_controller.cpp
  src/switch_geometry.cpp
  src/template_store.cpp
  src/upright_quads.cpp
  src/video_capture.cpp
  src/view_backend.cpp
  src/view_source.cpp
  src/viewport.cpp
  src/work_picture.cpp
  watch/server/server_watch.cpp
  watch/server/watch_hub.cpp
  watch/server/watch_registry.cpp
  watch/server/watch_series.cpp
  watch/server/watch_server.cpp
)
# The window frame source: ScreenCaptureKit on macOS (Objective-C++), none
# elsewhere (window_capture.h). Likewise listing the capture cards by their
# AVFoundation ids (capture_device.h).
if(APPLE)
  enable_language(OBJCXX)
  target_sources(gamepilot_core PRIVATE src/window_capture_mac.mm
    src/capture_device_list_mac.mm)
  set_source_files_properties(src/window_capture_mac.mm
    src/capture_device_list_mac.mm PROPERTIES COMPILE_OPTIONS "-fobjc-arc")
  target_link_libraries(gamepilot_core PUBLIC
    "-framework ScreenCaptureKit" "-framework CoreMedia"
    "-framework CoreVideo" "-framework CoreGraphics" "-framework AppKit"
    "-framework AVFoundation"
    "-framework Foundation")
else()
  target_sources(gamepilot_core PRIVATE src/window_capture_none.cpp
    src/capture_device_list_none.cpp)
endif()
target_include_directories(gamepilot_core PUBLIC src watch/server)
target_include_directories(gamepilot_core SYSTEM PUBLIC ${OpenCV_INCLUDE_DIRS})
target_link_libraries(gamepilot_core PUBLIC CoreLib ${OpenCV_LIBS})
if(WIN32)
  target_link_libraries(gamepilot_core PUBLIC ws2_32)
endif()
gamepilot_warnings(gamepilot_core)

set(GAMEPILOT_VERSION "dev" CACHE STRING "GamePilot daemon version string")

add_executable(gamepilot_daemon src/main.cpp)
target_link_libraries(gamepilot_daemon PRIVATE gamepilot_core)
target_compile_definitions(gamepilot_daemon PRIVATE
  GAMEPILOT_VERSION="${GAMEPILOT_VERSION}")
gamepilot_warnings(gamepilot_daemon)

# macOS keys the Camera permission to the binary's signature. The linker's
# ad-hoc signature changes on every build, so each rebuild asks again; a
# signature from one local identity keeps the permission across rebuilds
# (dev/macos/make_signing_identity.sh makes one).
set(GAMEPILOT_CODESIGN_IDENTITY "$ENV{GAMEPILOT_CODESIGN_IDENTITY}" CACHE STRING
  "macOS code-signing identity for gamepilot_daemon (empty: ad-hoc)")
if(APPLE AND GAMEPILOT_CODESIGN_IDENTITY)
  add_custom_command(TARGET gamepilot_daemon POST_BUILD
    COMMAND codesign --force --sign "${GAMEPILOT_CODESIGN_IDENTITY}"
      --identifier dev.gamepilot.daemon "$<TARGET_FILE:gamepilot_daemon>"
    VERBATIM)
endif()

add_executable(probe_images src/probe_images.cpp)
target_link_libraries(probe_images PRIVATE gamepilot_core)
gamepilot_warnings(probe_images)

add_executable(contact_sheet src/contact_sheet.cpp)
target_link_libraries(contact_sheet PRIVATE gamepilot_core)
gamepilot_warnings(contact_sheet)

add_executable(press_latency src/press_latency_tool.cpp)
target_link_libraries(press_latency PRIVATE gamepilot_core)
gamepilot_warnings(press_latency)

enable_testing()
foreach(test blob_find_test board_session_test camera_place_test
             capture_device_test
             cli_flags_test contracts_test
             holder_watch_test
             input_lease_test input_record_test keep_awake_test
             keyframe_match_test
             mask_patches_test
             lockstep_speed_test ocr_test pixel_shifts_probe_test pixel_shifts_test
             probes_test
             read_thread_test
             run_history_test run_scope_test stop_grace_test
             switch_backend_test
             switch_geometry_test upright_quads_test video_capture_test view_source_test watch_test
             watch_registry_test)
  add_executable(${test} tests/${test}.cpp)
  target_link_libraries(${test} PRIVATE gamepilot_core)
  target_compile_definitions(${test} PRIVATE
    GAMEPILOT_CONTRACTS_DIR="${CMAKE_CURRENT_SOURCE_DIR}/../protocol/v1"
    GAMEPILOT_RUN_FOLDERS_DIR="${CMAKE_CURRENT_SOURCE_DIR}/../protocol/run_folders"
    GAMEPILOT_SWITCH_IMAGES_DIR="${CMAKE_CURRENT_SOURCE_DIR}/../src/games/pokemon/frlg/readers/test/images/bag/switch/tmcase"
    GAMEPILOT_PLZA_IMAGES_DIR="${CMAKE_CURRENT_SOURCE_DIR}/../src/games/pokemon/plza/readers/test/images/switch"
    GAMEPILOT_SWITCH_CAPTURES_DIR="${CMAKE_CURRENT_SOURCE_DIR}/../src/games/pokemon/frlg/readers/test/images"
    GAMEPILOT_TEST_OUTPUT_DIR="${CMAKE_CURRENT_BINARY_DIR}")
  gamepilot_warnings(${test})
  add_test(NAME ${test} COMMAND ${test})
endforeach()

add_test(NAME probe_images_test
  COMMAND ${CMAKE_COMMAND} -DTOOL=$<TARGET_FILE:probe_images>
          -P ${CMAKE_CURRENT_SOURCE_DIR}/tests/probe_images_test.cmake
  WORKING_DIRECTORY ${CMAKE_CURRENT_SOURCE_DIR}/tests/probe_images)

# Optional TLA+ model checks (tests/tla/*.cfg): registered when
# GAMEPILOT_TLA2TOOLS is set in the environment or CMake cache.
set(GAMEPILOT_TLA2TOOLS "$ENV{GAMEPILOT_TLA2TOOLS}" CACHE FILEPATH
  "Path to tla2tools.jar for optional TLA+ ctest targets")
if(GAMEPILOT_TLA2TOOLS AND EXISTS "${GAMEPILOT_TLA2TOOLS}")
  file(GLOB _tla_cfgs "${CMAKE_CURRENT_SOURCE_DIR}/tests/tla/*.cfg")
  foreach(_cfg IN LISTS _tla_cfgs)
    get_filename_component(_spec "${_cfg}" NAME_WE)
    add_test(NAME "tla_${_spec}"
      COMMAND sh "${CMAKE_CURRENT_SOURCE_DIR}/../dev/test_tla.sh" "${_cfg}"
      WORKING_DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}/..")
    set_tests_properties("tla_${_spec}" PROPERTIES
      ENVIRONMENT "GAMEPILOT_TLA2TOOLS=${GAMEPILOT_TLA2TOOLS}")
  endforeach()
endif()
