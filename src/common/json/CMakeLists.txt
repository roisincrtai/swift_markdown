add_library(cetus_markdown_json STATIC json.cpp)
target_include_directories(cetus_markdown_json PUBLIC "${CMAKE_CURRENT_SOURCE_DIR}/..")
target_link_libraries(cetus_markdown_json PRIVATE cetus_markdown_utf8)
target_compile_features(cetus_markdown_json PUBLIC cxx_std_17)
