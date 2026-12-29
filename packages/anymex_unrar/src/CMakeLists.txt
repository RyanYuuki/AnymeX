cmake_minimum_required(VERSION 3.10)

project(anymex_unrar_library VERSION 0.0.1 LANGUAGES CXX)

set(UNRAR_SOURCES
  unrar/rar.cpp
  unrar/strlist.cpp
  unrar/strfn.cpp
  unrar/pathfn.cpp
  unrar/smallfn.cpp
  unrar/global.cpp
  unrar/file.cpp
  unrar/filefn.cpp
  unrar/filcreat.cpp
  unrar/archive.cpp
  unrar/arcread.cpp
  unrar/unicode.cpp
  unrar/system.cpp
  unrar/crypt.cpp
  unrar/crc.cpp
  unrar/rawread.cpp
  unrar/encname.cpp
  unrar/resource.cpp
  unrar/match.cpp
  unrar/timefn.cpp
  unrar/rdwrfn.cpp
  unrar/consio.cpp
  unrar/options.cpp
  unrar/errhnd.cpp
  unrar/rarvm.cpp
  unrar/secpassword.cpp
  unrar/rijndael.cpp
  unrar/getbits.cpp
  unrar/sha1.cpp
  unrar/sha256.cpp
  unrar/blake2s.cpp
  unrar/hash.cpp
  unrar/extinfo.cpp
  unrar/extract.cpp
  unrar/volume.cpp
  unrar/list.cpp
  unrar/find.cpp
  unrar/unpack.cpp
  unrar/headers.cpp
  unrar/threadpool.cpp
  unrar/rs16.cpp
  unrar/cmddata.cpp
  unrar/ui.cpp
  unrar/largepage.cpp
  unrar/filestr.cpp
  unrar/scantree.cpp
  unrar/dll.cpp
  unrar/qopen.cpp
)

if(WIN32)
  list(APPEND UNRAR_SOURCES
    unrar/isnt.cpp
    unrar/motw.cpp
  )
endif()

add_library(anymex_unrar SHARED
  anymex_unrar.cpp
  ${UNRAR_SOURCES}
)

set_target_properties(anymex_unrar PROPERTIES
  PUBLIC_HEADER anymex_unrar.h
  OUTPUT_NAME "anymex_unrar"
)

target_include_directories(anymex_unrar PRIVATE
  "${CMAKE_CURRENT_SOURCE_DIR}"
  "${CMAKE_CURRENT_SOURCE_DIR}/unrar"
)

target_compile_definitions(anymex_unrar PRIVATE
  RARDLL
  RAR_SMP
  SILENT
)

if(WIN32)
  target_compile_definitions(anymex_unrar PRIVATE
    _CRT_SECURE_NO_WARNINGS
  )
  target_link_libraries(anymex_unrar PRIVATE
    advapi32
    ole32
    oleaut32
    shell32
    user32
  )
else()
  set_target_properties(anymex_unrar PROPERTIES
    CXX_STANDARD 11
    CXX_STANDARD_REQUIRED ON
  )
  target_compile_definitions(anymex_unrar PRIVATE
    _FILE_OFFSET_BITS=64
    _LARGEFILE_SOURCE
  )
  target_compile_options(anymex_unrar PRIVATE
    -O2
    -Wno-logical-op-parentheses
    -Wno-switch
    -Wno-dangling-else
  )
  if(ANDROID)
    target_link_options(anymex_unrar PRIVATE "-Wl,-z,max-page-size=16384")
  else()
    target_compile_options(anymex_unrar PRIVATE -pthread)
    target_link_libraries(anymex_unrar PRIVATE pthread)
  endif()
endif()
