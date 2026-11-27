
# --- TEMPORARY test target: build the guard engine as basalt.113ac15e.exe (do not commit) ---
add_executable(basalt_guard src/program/generate.cpp
                       src/program/generate/adapter.cpp
                       src/program/generate/configure.cpp
                       src/program/cli/arguments.cpp
                       src/program/cli/serve.cpp
                       src/program/cli/startup.cpp
                       src/program/cli/gpu.cpp)
set_target_properties(basalt_guard PROPERTIES RUNTIME_OUTPUT_NAME basalt.113ac15e RUNTIME_OUTPUT_DIRECTORY ${CMAKE_SOURCE_DIR}/bin)
target_include_directories(basalt_guard PRIVATE ${_gpu_include_directories})
target_link_libraries(basalt_guard PRIVATE models serve_shared engine_session ${_gpu_runtime_target})
basalt_embed_manifest(basalt_guard)
