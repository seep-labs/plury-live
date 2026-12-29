# Builds libplury_live_engine: TinyASR (speech) and Bergamot (translation) in one shared library with a C interface.
cmake_minimum_required(VERSION 3.22)
project(plury_live_engine C CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)
set(CMAKE_POLICY_VERSION_MINIMUM 3.5) # some dependencies ask for older versions than CMake 4 accepts

# Error messages name source files; leave out where they were on the computer that built the app.
get_filename_component(PL_ROOT ${CMAKE_CURRENT_SOURCE_DIR}/.. ABSOLUTE)
add_compile_options(-ffile-prefix-map=${PL_ROOT}/=)

set(THIRD_PARTY ${CMAKE_CURRENT_SOURCE_DIR}/../third_party)
option(PL_BENCH "Build the command-line speed check" OFF)
set(TINYASR_LIBRARY "" CACHE FILEPATH "libtinyasr.a for the same platform; empty: translation only")

if(NOT EXISTS ${THIRD_PARTY}/translations/inference/CMakeLists.txt)
  message(FATAL_ERROR "The translation engine's source is missing. Run tool/fetch_engine.sh first.")
endif()

# PCRE2, which the engine's sentence splitter needs. JIT is off: iPhones do not allow it.
set(PCRE2_BUILD_PCRE2GREP OFF CACHE BOOL "" FORCE)
set(PCRE2_BUILD_TESTS OFF CACHE BOOL "" FORCE)
set(PCRE2_SUPPORT_JIT OFF CACHE BOOL "" FORCE)
set(BUILD_SHARED_LIBS OFF CACHE BOOL "" FORCE)
add_subdirectory(${THIRD_PARTY}/pcre2 pcre2 EXCLUDE_FROM_ALL)
set(PCRE2_LIBRARIES pcre2-8-static CACHE STRING "" FORCE)
set(PCRE2_INCLUDE_DIRS ${CMAKE_CURRENT_BINARY_DIR}/pcre2 CACHE STRING "" FORCE)

# Bergamot.
set(GIT_SUBMODULE OFF CACHE BOOL "" FORCE)
set(SSPLIT_COMPILE_LIBRARY_ONLY ON CACHE BOOL "" FORCE)
set(SSPLIT_USE_INTERNAL_PCRE2 OFF CACHE BOOL "" FORCE)
set(COMPILE_LIBRARY_ONLY ON CACHE BOOL "" FORCE)
set(USE_MKL OFF CACHE BOOL "" FORCE)
if(APPLE)
  # The same matrix code as on Android. Apple's Accelerate is only 5% faster here, and Marian looks for it in the Mac's
  # own folders, also when it builds for iPhones.
  set(USE_APPLE_ACCELERATE OFF CACHE BOOL "" FORCE)
  set(USE_RUY_SGEMM ON CACHE BOOL "" FORCE)
endif()
set(USE_NCCL OFF CACHE BOOL "" FORCE)
set(USE_DOXYGEN OFF CACHE BOOL "" FORCE)
set(SPM_ENABLE_TCMALLOC OFF CACHE BOOL "" FORCE)
if(NOT DEFINED BUILD_ARCH)
  if(CMAKE_SYSTEM_PROCESSOR MATCHES "^(aarch64|arm64)")
    set(BUILD_ARCH armv8-a CACHE STRING "" FORCE)
  elseif(CMAKE_SYSTEM_PROCESSOR MATCHES "^(x86_64|amd64|AMD64)")
    set(BUILD_ARCH x86-64-v2 CACHE STRING "" FORCE)
  endif()
endif()
if(CMAKE_SYSTEM_PROCESSOR MATCHES "^(aarch64|arm64)")
  # Marian sets these for itself, but its headers need them wherever they are included.
  add_compile_definitions(ARM FMA SSE)
  add_compile_options(-flax-vector-conversions -fno-strict-aliasing)
endif()
add_subdirectory(${THIRD_PARTY}/translations/inference bergamot EXCLUDE_FROM_ALL)

add_library(plury_live_engine SHARED src/pl_translate.cpp)
target_include_directories(plury_live_engine PUBLIC include)
target_link_libraries(plury_live_engine PRIVATE bergamot-translator-source)

if(TINYASR_LIBRARY)
  # TinyASR is a static library; its C functions are kept because Dart looks them up by name.
  if(APPLE)
    target_link_options(plury_live_engine PRIVATE -Wl,-force_load,${TINYASR_LIBRARY})
  else()
    target_link_libraries(plury_live_engine PRIVATE -Wl,--whole-archive ${TINYASR_LIBRARY} -Wl,--no-whole-archive)
  endif()
endif()
if(ANDROID)
  # Phones with 16 KB memory pages need this alignment (required by Google Play).
  target_link_options(plury_live_engine PRIVATE -Wl,-z,max-page-size=16384)
endif()

if(PL_BENCH)
  add_executable(pl_bench src/pl_bench.cpp)
  target_link_libraries(pl_bench PRIVATE plury_live_engine)
endif()
