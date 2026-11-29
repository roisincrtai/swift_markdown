set(app_sources
    Application.swift MarkdownDocument.swift MarkdownDocumentController.swift MarkdownTextEncoding.swift
    Viewer.swift DirectoryBrowser.swift Preview.swift PreviewPage.swift SourceEditor.swift
    ../config/SessionState.swift ../config/SessionStore.swift
    ../pdf/MarkdownPDFExporter.swift ../pdf/PDFPage.swift ../pdf/PDFPagination.swift ../pdf/PDFDocumentWriter.swift
)
set(preview "${CMAKE_CURRENT_SOURCE_DIR}/Preview.html")
set(print_style "${PROJECT_SOURCE_DIR}/src/pdf/Print.css")
set(license "${PROJECT_SOURCE_DIR}/share/license.txt")
set_source_files_properties("${preview}" "${print_style}" "${license}" PROPERTIES MACOSX_PACKAGE_LOCATION Resources)

set(CETUS_MARKDOWN_ICON "${PROJECT_SOURCE_DIR}/src/logo/logo.svg" CACHE FILEPATH "Selected vector app icon (SVG)")
if(NOT EXISTS "${CETUS_MARKDOWN_ICON}" OR NOT CETUS_MARKDOWN_ICON MATCHES "\\.[sS][vV][gG]$")
    message(FATAL_ERROR "CETUS_MARKDOWN_ICON must point to an existing SVG.")
endif()

set(icon_source_catalog "${PROJECT_SOURCE_DIR}/src/logo/Assets.xcassets")
set(icon_catalog "${CMAKE_CURRENT_BINARY_DIR}/AppAssets.xcassets")
set(icon_set "${icon_catalog}/AppIcon.appiconset")
set(icon_svg "${icon_set}/logo.svg")
configure_file("${icon_source_catalog}/Contents.json" "${icon_catalog}/Contents.json" COPYONLY)
configure_file("${icon_source_catalog}/AppIcon.appiconset/Contents.json" "${icon_set}/Contents.json" COPYONLY)
configure_file("${CETUS_MARKDOWN_ICON}" "${icon_svg}" COPYONLY)

set(icon_output "${CMAKE_CURRENT_BINARY_DIR}/icon-output")
set(compiled_icon "${icon_output}/Assets.car")
add_custom_command(
    OUTPUT "${compiled_icon}"
    COMMAND "${PROJECT_SOURCE_DIR}/src/scripts/macos/compile_icon.sh"
            "${icon_output}" "${CMAKE_OSX_DEPLOYMENT_TARGET}" "${icon_catalog}"
    DEPENDS "${icon_svg}" "${icon_catalog}/Contents.json" "${icon_set}/Contents.json"
            "${PROJECT_SOURCE_DIR}/src/scripts/macos/compile_icon.sh"
    COMMENT "Compiling the vector app icon"
    VERBATIM
)
set_source_files_properties("${icon_svg}" "${compiled_icon}" PROPERTIES MACOSX_PACKAGE_LOCATION Resources)

set(cetus_markdown_bundle_id "com.cetuslab.cetusmarkdown")
set(cetus_markdown_app_name "Cetus Markdown")
set(CETUS_MARKDOWN_BUILD_NUMBER "1" CACHE STRING "macOS bundle build number")
if(NOT CETUS_MARKDOWN_BUILD_NUMBER MATCHES "^[0-9]+([.][0-9]+)?([.][0-9]+)?$")
    message(FATAL_ERROR "CETUS_MARKDOWN_BUILD_NUMBER must contain one to three period-separated integers.")
endif()
set(cetus_markdown_unsigned_dir "${PROJECT_SOURCE_DIR}/build/unsigned")
set(cetus_markdown_dist_dir "${PROJECT_SOURCE_DIR}/build/dist")
set(cetus_markdown_entitlements "${CMAKE_CURRENT_SOURCE_DIR}/CetusMarkdown.entitlements")
set(cetus_markdown_app_store_plist_value "<false/>")
set(cetus_markdown_documents_usage
    "<key>NSDocumentsFolderUsageDescription</key><string>${cetus_markdown_app_name} browses Documents to show Markdown and plain-text files in the Directory sidebar.</string>")
if(CETUS_MARKDOWN_APP_STORE)
    string(APPEND cetus_markdown_unsigned_dir "/app-store")
    string(APPEND cetus_markdown_dist_dir "/app-store")
    set(cetus_markdown_entitlements "${CMAKE_CURRENT_SOURCE_DIR}/CetusMarkdown-AppStore.entitlements")
    set(cetus_markdown_app_store_plist_value "<true/>")
    set(cetus_markdown_documents_usage "")
endif()
configure_file(Info.plist.in "${CMAKE_CURRENT_BINARY_DIR}/Info.plist" @ONLY)
add_executable(CetusMarkdown MACOSX_BUNDLE ${app_sources} "${preview}" "${print_style}" "${license}" "${icon_svg}" "${compiled_icon}"
    ../bridge/markdown_bridge.cpp
)
target_link_libraries(CetusMarkdown PRIVATE cetus_markdown_core cetus_markdown_config
    "-framework AppKit" "-framework Foundation" "-framework SwiftUI" "-framework WebKit"
    "-framework UniformTypeIdentifiers" "-framework CoreGraphics"
)
target_include_directories(CetusMarkdown PRIVATE ../bridge ../config)
set_target_properties(CetusMarkdown PROPERTIES
    Swift_MODULE_NAME CetusMarkdown
    OUTPUT_NAME "${cetus_markdown_app_name}"
    MACOSX_BUNDLE_GUI_IDENTIFIER "${cetus_markdown_bundle_id}"
    MACOSX_BUNDLE_INFO_PLIST "${CMAKE_CURRENT_BINARY_DIR}/Info.plist"
    XCODE_ATTRIBUTE_PRODUCT_BUNDLE_IDENTIFIER "${cetus_markdown_bundle_id}"
    XCODE_ATTRIBUTE_MARKETING_VERSION "${PROJECT_VERSION}"
    XCODE_ATTRIBUTE_CURRENT_PROJECT_VERSION "${CETUS_MARKDOWN_BUILD_NUMBER}"
    XCODE_ATTRIBUTE_CODE_SIGNING_ALLOWED "NO"
    XCODE_ATTRIBUTE_CODE_SIGN_ENTITLEMENTS "${cetus_markdown_entitlements}"
    XCODE_ATTRIBUTE_SWIFT_VERSION "5.0"
    XCODE_ATTRIBUTE_SWIFT_INCLUDE_PATHS "$(inherited) \"${PROJECT_SOURCE_DIR}/src/bridge\" \"${PROJECT_SOURCE_DIR}/src/config\""
    RUNTIME_OUTPUT_DIRECTORY "${cetus_markdown_unsigned_dir}"
    RUNTIME_OUTPUT_DIRECTORY_RELEASE "${cetus_markdown_unsigned_dir}"
    RUNTIME_OUTPUT_DIRECTORY_DEBUG "${cetus_markdown_unsigned_dir}/Debug"
    RUNTIME_OUTPUT_DIRECTORY_RELWITHDEBINFO "${cetus_markdown_unsigned_dir}/RelWithDebInfo"
    RUNTIME_OUTPUT_DIRECTORY_MINSIZEREL "${cetus_markdown_unsigned_dir}/MinSizeRel"
)

if(CETUS_MARKDOWN_APP_STORE)
    set_target_properties(CetusMarkdown PROPERTIES
        XCODE_ATTRIBUTE_CODE_SIGNING_ALLOWED "$(CETUS_STORE_SIGNING)"
        XCODE_ATTRIBUTE_CODE_SIGN_STYLE Automatic
        XCODE_ATTRIBUTE_CONFIGURATION_BUILD_DIR "$(CETUS_STORE_APP_OUTPUT_DIR)"
        XCODE_ATTRIBUTE_CETUS_STORE_APP_OUTPUT_DIR "${cetus_markdown_unsigned_dir}$<$<NOT:$<CONFIG:Release>>:/$<CONFIG>>"
        XCODE_ATTRIBUTE_CETUS_STORE_SIGNING NO
        XCODE_ATTRIBUTE_INSTALL_PATH "/Applications"
        XCODE_ATTRIBUTE_SKIP_INSTALL NO
    )
endif()

if(CMAKE_GENERATOR MATCHES "Ninja")
    if(CMAKE_OSX_ARCHITECTURES)
        list(LENGTH CMAKE_OSX_ARCHITECTURES architecture_count)
        if(architecture_count GREATER 1)
            message(FATAL_ERROR "Use the Xcode preset to build multiple macOS architectures.")
        endif()
        set(swift_architecture "${CMAKE_OSX_ARCHITECTURES}")
    else()
        set(swift_architecture "${CMAKE_SYSTEM_PROCESSOR}")
    endif()
    set(swift_target "${swift_architecture}-apple-macosx${CMAKE_OSX_DEPLOYMENT_TARGET}")
    target_compile_options(CetusMarkdown PRIVATE "$<$<COMPILE_LANGUAGE:Swift>:SHELL:-target ${swift_target}>")
    target_link_options(CetusMarkdown PRIVATE "SHELL:-target ${swift_target}")
    add_custom_command(TARGET CetusMarkdown POST_BUILD
        COMMAND "${CMAKE_COMMAND}" -E rm -f "$<TARGET_FILE_DIR:CetusMarkdown>/main.d"
        VERBATIM
    )
endif()

set(CODE_SIGN_IDENTITY "" CACHE STRING "Signing identity for deploy. Empty auto-detects. Set - for ad hoc.")
if(NOT CETUS_MARKDOWN_APP_STORE)
    add_custom_target(deploy
        COMMAND "${PROJECT_SOURCE_DIR}/src/scripts/macos/deploy.sh"
                "$<TARGET_BUNDLE_DIR:CetusMarkdown>" "${cetus_markdown_dist_dir}"
                "${PROJECT_VERSION}" "${CODE_SIGN_IDENTITY}"
        DEPENDS CetusMarkdown
        USES_TERMINAL
        VERBATIM
    )
endif()

add_custom_target(sign
    COMMAND "${PROJECT_SOURCE_DIR}/src/scripts/macos/deploy.sh"
            "$<TARGET_BUNDLE_DIR:CetusMarkdown>" "${cetus_markdown_dist_dir}"
            "${PROJECT_VERSION}" "${CODE_SIGN_IDENTITY}" --app-only
    DEPENDS CetusMarkdown
    USES_TERMINAL
    VERBATIM
)

if(BUILD_TESTING)
    add_executable(markdown_encoding_tests MarkdownTextEncoding.swift tests/markdown_encoding_tests.swift)
    target_link_libraries(markdown_encoding_tests PRIVATE "-framework Foundation" "-framework CoreFoundation")
    set_target_properties(markdown_encoding_tests PROPERTIES XCODE_ATTRIBUTE_CODE_SIGNING_ALLOWED "NO")
    add_test(NAME markdown.encoding COMMAND markdown_encoding_tests)

    add_executable(session_state_tests ../config/SessionState.swift ../config/tests/session_state_tests.swift)
    target_link_libraries(session_state_tests PRIVATE cetus_markdown_config c++ "-framework Foundation" "-framework CoreGraphics")
    set_target_properties(session_state_tests PROPERTIES
        XCODE_ATTRIBUTE_SWIFT_INCLUDE_PATHS "$(inherited) \"${PROJECT_SOURCE_DIR}/src/config\""
        XCODE_ATTRIBUTE_CODE_SIGNING_ALLOWED "NO"
    )
    add_test(NAME config.session COMMAND session_state_tests)

    add_executable(pdf_page_tests
        ../pdf/PDFPage.swift ../pdf/PDFPagination.swift ../pdf/PDFDocumentWriter.swift ../pdf/tests/pdf_page_tests.swift)
    target_link_libraries(pdf_page_tests PRIVATE "-framework Foundation" "-framework CoreGraphics")
    set_target_properties(pdf_page_tests PROPERTIES XCODE_ATTRIBUTE_CODE_SIGNING_ALLOWED "NO")
    add_test(NAME pdf.html COMMAND pdf_page_tests)
endif()
