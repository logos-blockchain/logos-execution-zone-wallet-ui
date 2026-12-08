#pragma once

#include <cctype>
#include <cstdint>
#include <string>
#include <vector>

// Where a deposit from the Logos Blockchain lands, as the backend hands it to another app: the
// answer to lez.choose_deposit_account and the params of blockchain.bridge, one shape both ways.
// The deposit code is base58 of LEZ's DepositMetadata for a public account, 01 00 00 + the
// account's 32-byte key commitment. Plain C++, so tests/deposit_target_test.cpp checks it alone.
namespace deposit_target {

// 64 hex characters, either case.
inline bool isHex32(const std::string &s) {
    if (s.size() != 64) return false;
    for (char c : s)
        if (!std::isxdigit(static_cast<unsigned char>(c))) return false;
    return true;
}

inline std::string lower(std::string s) {
    for (char &c : s) c = static_cast<char>(std::tolower(static_cast<unsigned char>(c)));
    return s;
}

// Bitcoin's base58 alphabet, as Base58.js in the view. "" for an odd length or a non-hex digit.
inline std::string base58FromHex(const std::string &hex) {
    static const char kAlphabet[] = "123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz";
    if (hex.empty() || hex.size() % 2 != 0) return {};
    std::vector<std::uint8_t> bytes;
    for (std::size_t i = 0; i < hex.size(); i += 2) {
        if (!std::isxdigit(static_cast<unsigned char>(hex[i]))
            || !std::isxdigit(static_cast<unsigned char>(hex[i + 1])))
            return {};
        bytes.push_back(static_cast<std::uint8_t>(std::stoi(hex.substr(i, 2), nullptr, 16)));
    }
    std::size_t zeros = 0;
    while (zeros < bytes.size() && bytes[zeros] == 0) ++zeros;
    std::vector<int> digits;  // base 58, least significant first
    for (std::uint8_t byte : bytes) {
        int carry = byte;
        for (int &d : digits) {
            carry += d * 256;
            d = carry % 58;
            carry /= 58;
        }
        while (carry > 0) {
            digits.push_back(carry % 58);
            carry /= 58;
        }
    }
    std::string out(zeros, '1');
    for (auto it = digits.rbegin(); it != digits.rend(); ++it) out += kAlphabet[*it];
    return out;
}

// The deposit code for a public account's key commitment (64 hex); "" when it isn't one.
inline std::string depositCode(const std::string &commitmentHex) {
    if (!isHex32(commitmentHex)) return {};
    return base58FromHex("010000" + lower(commitmentHex));
}

}  // namespace deposit_target
