# Build private PIC archives. vgmstream's BUILD_STATIC is for standalone executables.
if(POLICY CMP0135)
    # Preserve release tarball timestamps
    set(extract_options DOWNLOAD_EXTRACT_TIMESTAMP TRUE)
endif()
# Prevent upstream mark_as_advanced() from shadowing our find variables
set(CMAKE_POLICY_DEFAULT_CMP0102 NEW)
include(ExternalProject)
enable_language(C)
find_program(CODEC_MAKE make REQUIRED)

set(codec_root "${CMAKE_CURRENT_BINARY_DIR}/codecs")
set(codec_prefix "${codec_root}/install")
set(codec_include "${codec_prefix}/include")
set(codec_flags "-O2 -fPIC -ffunction-sections -fdata-sections")
file(MAKE_DIRECTORY "${codec_include}")

function(build_codec name url hash)
    cmake_parse_arguments(ARG "" "" "LIBRARIES;DEPENDS;OPTIONS" ${ARGN})
    set(archives)
    foreach(lib IN LISTS ARG_LIBRARIES)
        set(archive "${codec_prefix}/lib/lib${lib}.a")
        list(APPEND archives "${archive}")
        add_library(${lib} STATIC IMPORTED)
        set_target_properties(${lib} PROPERTIES IMPORTED_LOCATION "${archive}")
        add_dependencies(${lib} codec_${name})
    endforeach()

    ExternalProject_Add(codec_${name}
        PREFIX "${codec_root}/${name}"
        DOWNLOAD_DIR "${codec_root}/downloads"
        URL "${url}"
        URL_HASH SHA256=${hash}
        ${extract_options}
        DEPENDS ${ARG_DEPENDS}
        CONFIGURE_COMMAND
            "${CMAKE_COMMAND}" -E env "CC=${CMAKE_C_COMPILER}" "CFLAGS=${codec_flags}"
            --unset=PKG_CONFIG_PATH "PKG_CONFIG_LIBDIR=${codec_prefix}/lib/pkgconfig"
            <SOURCE_DIR>/configure --prefix=${codec_prefix} --enable-static --disable-shared ${ARG_OPTIONS}
        BUILD_COMMAND "${CODEC_MAKE}" -j4
        COMMAND "${CODEC_MAKE}" install
        BUILD_BYPRODUCTS ${archives}
        INSTALL_COMMAND ""
    )
endfunction()

build_codec(ogg https://downloads.xiph.org/releases/ogg/libogg-1.3.5.tar.xz
    c4d91be36fc8e54deae7575241e03f4211eb102afb3fc0775fbbc1b740016705
    LIBRARIES ogg)
build_codec(vorbis https://downloads.xiph.org/releases/vorbis/libvorbis-1.3.7.tar.xz
    b33cc4934322bcbf6efcbacf49e3ca01aadbea4114ec9589d1b1e9d20f72954b
    LIBRARIES vorbisfile vorbis DEPENDS codec_ogg OPTIONS --with-ogg=${codec_prefix})
build_codec(speex https://downloads.xiph.org/releases/speex/speex-1.2.1.tar.gz
    4b44d4f2b38a370a2d98a78329fefc56a0cf93d1c1be70029217baae6628feea
    LIBRARIES speex OPTIONS --disable-binaries)
build_codec(mpg123 https://www.mpg123.de/download/mpg123-1.33.7.tar.bz2
    31d0e35a4ca567ec9b5ebda6c3062bb4435d6d3eacd6ef0d95cadd7854dc03ee
    LIBRARIES mpg123 OPTIONS --with-pic --disable-programs --disable-modules)
build_codec(opus https://downloads.xiph.org/releases/opus/opus-1.6.1.tar.gz
    6ffcb593207be92584df15b32466ed64bbec99109f007c82205f0194572411a1
    LIBRARIES opus OPTIONS --disable-extra-programs --disable-doc)

# Share the format list with vgmstream's Windows build
set(options_file "${CMAKE_CURRENT_SOURCE_DIR}/3rdparty/vgmstream/ext_libs/extra/ffmpeg_options.txt")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${options_file}")
set(formats)
foreach(kind IN ITEMS demuxer parser decoder)
    file(STRINGS "${options_file}" options REGEX "^--enable-${kind}=.+")
    if(NOT options)
        message(FATAL_ERROR "Missing FFmpeg ${kind} list in ${options_file}")
    endif()
    list(APPEND formats ${options})
endforeach()
build_codec(ffmpeg https://ffmpeg.org/releases/ffmpeg-9.0.2.tar.xz
    8c3850283eb25fa026482078a04051e0be17347b09ef81a0849bec15a96e002e
    LIBRARIES avformat avcodec swresample avutil DEPENDS codec_opus
    OPTIONS --cc=${CMAKE_C_COMPILER} --enable-pic --pkg-config-flags=--static
            --disable-debug --disable-programs --disable-doc
            --disable-network --disable-avdevice --disable-avfilter --disable-swscale
            --disable-autodetect --disable-everything --enable-libopus ${formats})

# Supply the archives to vgmstream's find modules before they search the host
foreach(lib IN ITEMS ogg vorbis vorbisfile speex)
    string(TOUPPER "${lib}" component)
    set(${component}_INCLUDE_DIR "${codec_include}")
    set(${component}_LIBRARY "${codec_prefix}/lib/lib${lib}.a")
endforeach()
set(MPG123_INCLUDE_DIR "${codec_include}")
set(MPG123_LIBRARIES "${codec_prefix}/lib/libmpg123.a")
set(FFMPEG_INCLUDE_DIRS "${codec_include}")
set(FFMPEG_LIBRARIES avformat avcodec swresample avutil opus)
foreach(lib IN ITEMS avformat avcodec swresample avutil)
    string(TOUPPER "${lib}" component)
    set(${component}_INCLUDE_DIRS "${codec_include}")
    set(${component}_LIBRARIES ${lib})
endforeach()

set(AVFORMAT_VERSION 63)
set(AVCODEC_VERSION 63)
set(SWRESAMPLE_VERSION 7)
set(AVUTIL_VERSION 61)
