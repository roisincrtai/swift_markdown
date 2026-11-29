add_library(cetus_markdown_yaml STATIC yaml.cpp yaml_parser.cpp yaml_scanner.cpp)
target_include_directories(cetus_markdown_yaml PUBLIC "${CMAKE_CURRENT_SOURCE_DIR}/..")
target_link_libraries(cetus_markdown_yaml PUBLIC cetus_markdown_json)
target_compile_features(cetus_markdown_yaml PUBLIC cxx_std_17)
