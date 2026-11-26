cmake_minimum_required(VERSION 3.14)
project(LEZWalletPlugin LANGUAGES CXX)

if(DEFINED ENV{LOGOS_MODULE_BUILDER_ROOT})
    include($ENV{LOGOS_MODULE_BUILDER_ROOT}/cmake/LogosModule.cmake)
else()
    message(FATAL_ERROR "LogosModule.cmake not found. Set LOGOS_MODULE_BUILDER_ROOT.")
endif()

# The testnet preset ships with the release, in metadata.json next to the version: the sequencer
# the network page offers, and the channel a deposit to this wallet has to name. The channel
# decides where a deposit's funds go, so it is not looked up at run time. Release process: keep
# channel_id equal to the Blockchain app's lez_channel_id.
file(READ "${CMAKE_CURRENT_SOURCE_DIR}/metadata.json" LEZ_METADATA)
string(JSON LEZ_TESTNET_SEQUENCER GET "${LEZ_METADATA}" lez_testnet sequencer)
string(JSON LEZ_TESTNET_CHANNEL_ID GET "${LEZ_METADATA}" lez_testnet channel_id)
if(NOT LEZ_TESTNET_CHANNEL_ID MATCHES "^[0-9a-f]+$")
    message(FATAL_ERROR "metadata.json: lez_testnet.channel_id must be lowercase hex")
endif()
string(LENGTH "${LEZ_TESTNET_CHANNEL_ID}" LEZ_TESTNET_CHANNEL_ID_LENGTH)
if(NOT LEZ_TESTNET_CHANNEL_ID_LENGTH EQUAL 64)
    message(FATAL_ERROR "metadata.json: lez_testnet.channel_id must be 64 hex characters")
endif()
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/metadata.json")
add_compile_definitions(
    LEZ_TESTNET_SEQUENCER="${LEZ_TESTNET_SEQUENCER}"
    LEZ_TESTNET_CHANNEL_ID="${LEZ_TESTNET_CHANNEL_ID}"
)

logos_module(
    NAME lez_wallet_ui
    REP_FILE src/LEZWalletBackend.rep
    SOURCES
        src/LEZWalletPluginInterface.h
        src/LEZWalletPlugin.h
        src/LEZWalletPlugin.cpp
        src/LEZWalletBackend.h
        src/LEZWalletBackend.cpp
        src/LEZWalletAccountModel.h
        src/LEZWalletAccountModel.cpp
        src/LEZAccountFilterModel.h
        src/LEZAccountFilterModel.cpp
        src/explorer/ExplorerService.h
        src/explorer/ExplorerService.cpp
        src/explorer/sync_status.h
    FIND_PACKAGES
        Qt6Gui
    LINK_LIBRARIES
        Qt6::Gui
)
