cmake_minimum_required(VERSION 3.14)
project(LEZWalletPlugin LANGUAGES CXX)

if(DEFINED ENV{LOGOS_MODULE_BUILDER_ROOT})
    include($ENV{LOGOS_MODULE_BUILDER_ROOT}/cmake/LogosModule.cmake)
else()
    message(FATAL_ERROR "LogosModule.cmake not found. Set LOGOS_MODULE_BUILDER_ROOT.")
endif()

# The networks this release knows ship in metadata.json next to the version: for each preset,
# the sequencer the network page offers and the channel a deposit to this wallet has to name.
# The channel decides where a deposit's funds go, so it is data from the release, never looked up
# at run time. Release process: keep testnet's channel_id equal to the Blockchain app's
# lez_channel_id.
# `indexer` is the network's indexer the Explorer reads from (JSON-RPC), "" when it has none: then
# the Explorer follows the channel through the local Blockchain node. A stopgap until lez_core can
# read a network's sequencer RPC (the indexer is gone upstream, logos-execution-zone #1184).
file(READ "${CMAKE_CURRENT_SOURCE_DIR}/metadata.json" LEZ_METADATA)
foreach(net testnet devnet)
    string(TOUPPER "${net}" NET)
    string(JSON LEZ_${NET}_SEQUENCER GET "${LEZ_METADATA}" lez_networks ${net} sequencer)
    string(JSON LEZ_${NET}_CHANNEL_ID GET "${LEZ_METADATA}" lez_networks ${net} channel_id)
    string(JSON LEZ_${NET}_INDEXER GET "${LEZ_METADATA}" lez_networks ${net} indexer)
    # The chain id the network's Blockchain node reports (blockchain_module get_chain_id), "" when
    # not known: the Explorer then doesn't compare it.
    string(JSON LEZ_${NET}_CHAIN_ID GET "${LEZ_METADATA}" lez_networks ${net} chain_id)
    if(NOT LEZ_${NET}_INDEXER STREQUAL "" AND NOT LEZ_${NET}_INDEXER MATCHES "^https?://[^ \"]+$")
        message(FATAL_ERROR "metadata.json: lez_networks.${net}.indexer must be an http(s) URL or empty")
    endif()
    if(NOT LEZ_${NET}_CHANNEL_ID MATCHES "^[0-9a-f]+$")
        message(FATAL_ERROR "metadata.json: lez_networks.${net}.channel_id must be lowercase hex")
    endif()
    string(LENGTH "${LEZ_${NET}_CHANNEL_ID}" channel_length)
    if(NOT channel_length EQUAL 64)
        message(FATAL_ERROR "metadata.json: lez_networks.${net}.channel_id must be 64 hex characters")
    endif()
endforeach()
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/metadata.json")
add_compile_definitions(
    LEZ_TESTNET_SEQUENCER="${LEZ_TESTNET_SEQUENCER}"
    LEZ_TESTNET_CHANNEL_ID="${LEZ_TESTNET_CHANNEL_ID}"
    LEZ_DEVNET_SEQUENCER="${LEZ_DEVNET_SEQUENCER}"
    LEZ_DEVNET_CHANNEL_ID="${LEZ_DEVNET_CHANNEL_ID}"
    LEZ_TESTNET_INDEXER="${LEZ_TESTNET_INDEXER}"
    LEZ_DEVNET_INDEXER="${LEZ_DEVNET_INDEXER}"
    LEZ_TESTNET_CHAIN_ID="${LEZ_TESTNET_CHAIN_ID}"
    LEZ_DEVNET_CHAIN_ID="${LEZ_DEVNET_CHAIN_ID}"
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
        src/explorer/explorer_data.h
    FIND_PACKAGES
        Qt6Gui
        Qt6Network
    LINK_LIBRARIES
        Qt6::Gui
        Qt6::Network
)
