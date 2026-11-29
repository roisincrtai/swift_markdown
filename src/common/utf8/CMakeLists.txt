add_library(cetus_markdown_utf8 STATIC utf8.cpp)
target_include_directories(cetus_markdown_utf8 PUBLIC "${CMAKE_CURRENT_SOURCE_DIR}/..")
target_compile_features(cetus_markdown_utf8 PUBLIC cxx_std_17)
