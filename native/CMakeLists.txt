# The game's sound library: Amplitude Audio SDK's spatial parts + a Godot AudioStream. See build.sh.
cmake_minimum_required(VERSION 3.22)
project(dust_audio CXX C)
set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)
set(CMAKE_CXX_VISIBILITY_PRESET hidden)
set(CMAKE_VISIBILITY_INLINES_HIDDEN ON)
set(GODOTCPP_TARGET template_release CACHE STRING "")
set(GODOTCPP_API_VERSION 4.8 CACHE STRING "")
set(GODOTCPP_BUILD_PROFILE ${CMAKE_CURRENT_SOURCE_DIR}/classes.json CACHE STRING "")
add_subdirectory(${GODOT_CPP} godot-cpp)

set(A ${AMPLITUDE}/src)
add_library(dust_audio SHARED src/space.cpp src/register.cpp
	${A}/HRTF/HRIRSphere.cpp ${A}/DSP/SummingStereoConvolver.cpp ${A}/DSP/ConvolverKernel.cpp ${A}/DSP/FFT.cpp
	${A}/DSP/SplitComplex.cpp ${A}/Math/FaceBSPTree.cpp ${A}/Math/KDTree.cpp ${A}/Math/Geometry.cpp
	${A}/Math/BarycentricCoordinates.cpp ${A}/Core/Memory.cpp ${A}/Core/Common.cpp ${A}/IO/File.cpp ${A}/IO/MemoryFile.cpp ${A}/IO/Log.cpp
	${A}/Utils/Utils.cpp)
file(GLOB_RECURSE PARTS ${A}/Utils/Freeverb/*.cpp ${A}/Utils/pffft/*.c* ${A}/Utils/SmMalloc/*.cpp ${A}/Utils/Audio/FFT/*.cpp)
target_sources(dust_audio PRIVATE ${PARTS})
target_include_directories(dust_audio PRIVATE ${A} ${AMPLITUDE}/include ${XSIMD}/include ${EIGEN})
target_compile_definitions(dust_audio PRIVATE AM_BUILDSYSTEM_STATIC AM_BUILDSYSTEM_BUILDING_AMPLITUDE AM_NO_ASSERTS AM_NO_MEMORY_STATS
	AM_PLATFORM_WIN=$<BOOL:${WIN32}> AM_PLATFORM_LINUX=$<PLATFORM_ID:Linux> AM_PLATFORM_APPLE=$<BOOL:${APPLE}> AM_PLATFORM_MACOS=$<BOOL:${APPLE}>
	AM_PLATFORM_IOS=0 AM_PLATFORM_ANDROID=$<PLATFORM_ID:Android> AM_PLATFORM_UNIX=$<BOOL:${UNIX}> AM_PLATFORM_EMSCRIPTEN=0)
target_link_libraries(dust_audio PRIVATE godot-cpp)
if(ANDROID)
	target_link_libraries(dust_audio PRIVATE log android)
	target_link_options(dust_audio PRIVATE -Wl,-z,max-page-size=16384)
endif()
if(NOT APPLE AND NOT MSVC)
	target_compile_options(dust_audio PRIVATE -ffunction-sections -fdata-sections)
	target_link_options(dust_audio PRIVATE -Wl,--gc-sections -Wl,-z,defs -s)
endif()
