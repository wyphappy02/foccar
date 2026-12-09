# Please see README.md for build instructions

cmake_minimum_required(VERSION 3.16.4)

set(CMAKE_SYSTEM_NAME Generic)

set(CMAKE_SYSTEM_PROCESSOR arm)

# Use add_library() with the STATIC option to name the source file in the generated project.
# This avoids running the linker and is intended for use with cross-compiling toolchains that
# cannot link without custom flags or linker scripts
set(CMAKE_TRY_COMPILE_TARGET_TYPE STATIC_LIBRARY)

set(CMAKE_CONFIGURATION_TYPES Debug Release RelWithDebInfo MinSizeRel)

if(BUILD_KIT)
	message(NOTICE "Build Kit is defined as ${BUILD_KIT}")
endif()

message(NOTICE "CMAKE_CURRENT_BINARY_DIR is defined as ${CMAKE_CURRENT_BINARY_DIR}")

get_property(isMultiConfig GLOBAL PROPERTY GENERATOR_IS_MULTI_CONFIG)

if(isMultiConfig)
    message(NOTICE "Multi-config generator(${CMAKE_GENERATOR}) is active")
else()
    message(NOTICE "Single-config generator(${CMAKE_GENERATOR}) is active")
	if(DEFINED CMAKE_BUILD_TYPE)
	 	message(NOTICE "CMAKE_BUILD_TYPE is defined as ${CMAKE_BUILD_TYPE}")
	elseif(DEFINED BUILD_TYPE)
		set(CMAKE_BUILD_TYPE ${BUILD_TYPE})
		message(NOTICE "CMAKE_BUILD_TYPE is set to BUILD_TYPE ENV ${CMAKE_BUILD_TYPE}")
	else()
		message(FATAL_ERROR "Please specify the CMAKE_BUILD_TYPE with -DCMAKE_BUILD_TYPE=")
	endif()
    #set(CMAKE_RUNTIME_OUTPUT_DIRECTORY ${CMAKE_CURRENT_BINARY_DIR}/${CMAKE_BUILD_TYPE})
	message(NOTICE "CMAKE_RUNTIME_OUTPUT_DIRECTORY is defined as ${CMAKE_RUNTIME_OUTPUT_DIRECTORY}")
endif()

cmake_minimum_required(VERSION 3.16.4)

# Project configuration
project(foccar
	VERSION 1.0.0
	LANGUAGES C CXX ASM)

set(CMAKE_CROSSCOMPILING "TRUE")
set(CMAKE_EXPORT_COMPILE_COMMANDS "TRUE")

include(${CMAKE_CURRENT_LIST_DIR}/Config.cmake)

include(${CMAKE_CURRENT_LIST_DIR}/cmake/GeneratedCfg.cmake)

# If required user can amend RASC generated flags here, e.g. list(REMOVE_ITEM RASC_CMAKE_C_FLAGS "-Wall")

include(${CMAKE_CURRENT_LIST_DIR}/cmake/GeneratedSrc.cmake)

# ============================================================================
# 自动收录 src/ 下新增的源文件与子文件夹
# ----------------------------------------------------------------------------
# RASC 生成的 cmake/GeneratedSrc.cmake 只在 configure 阶段做一次
# file(GLOB_RECURSE ...)，所以新建 .c 文件或新建子文件夹后不会进入编译，
# 必须先手动重新 configure（删 build 目录或跑 CMake: Configure）才行。
#
# 下面用 CONFIGURE_DEPENDS 让构建系统在每次 build 前检查 src/ 内容：
# 一旦发现新增/删除，就自动重新 configure 一次，GeneratedSrc.cmake 随之
# 重新扫描，新文件自动参与编译。本文件不会被 RASC 重新生成覆盖。
# ============================================================================

file(GLOB_RECURSE FOCCAR_AUTO_SOURCES CONFIGURE_DEPENDS
    "${CMAKE_CURRENT_SOURCE_DIR}/src/*.c"
    "${CMAKE_CURRENT_SOURCE_DIR}/src/*.cpp"
    "${CMAKE_CURRENT_SOURCE_DIR}/src/*.cc"
    "${CMAKE_CURRENT_SOURCE_DIR}/src/*.cxx"
    "${CMAKE_CURRENT_SOURCE_DIR}/src/*.S"
    "${CMAKE_CURRENT_SOURCE_DIR}/src/*.s"
    "${CMAKE_CURRENT_SOURCE_DIR}/src/*.sx"
    "${CMAKE_CURRENT_SOURCE_DIR}/src/*.asm"
    "${CMAKE_CURRENT_SOURCE_DIR}/src/*.msa"
)

# 新建的子文件夹自动加入头文件搜索路径，免得每次都回来改 CMakeLists
file(GLOB_RECURSE FOCCAR_AUTO_DIRS CONFIGURE_DEPENDS LIST_DIRECTORIES true
    "${CMAKE_CURRENT_SOURCE_DIR}/src/*"
)

# GeneratedSrc.cmake 已经收录的不重复添加（正常重配后应为空列表）
list(REMOVE_ITEM FOCCAR_AUTO_SOURCES ${EXCLUDED_SOURCE_FILES} ${ALL_FILES})

if(FOCCAR_AUTO_SOURCES)
    target_sources(${PROJECT_NAME}.elf PRIVATE ${FOCCAR_AUTO_SOURCES})
    list(LENGTH FOCCAR_AUTO_SOURCES _foccar_n)
    message(NOTICE "foccar: 自动追加 ${_foccar_n} 个未被 GeneratedSrc.cmake 收录的源文件")
endif()

foreach(_foccar_dir IN LISTS FOCCAR_AUTO_DIRS)
    if(IS_DIRECTORY "${_foccar_dir}")
        target_include_directories(${PROJECT_NAME}.elf PRIVATE "${_foccar_dir}")
    endif()
endforeach()
