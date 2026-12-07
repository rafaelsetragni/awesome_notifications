#pragma once

#include <cstdint>
#include <optional>
#include <string>
#include <vector>

namespace awesome_notifications_unifiedpush {

using Bytes = std::vector<uint8_t>;

/// The Web Push keys of this app (the state's `keys`): a P-256 key pair and
/// the auth secret, as web_push_crypto.dart keeps them.
struct WebPushKeys {
  Bytes privateKey;  // 32 bytes
  Bytes publicKey;   // 65 bytes, uncompressed
  Bytes authSecret;  // 16 bytes
};

/// Whether libcrypto, which the decryption needs, could be loaded.
bool Available();

/// Decodes base64url, with or without padding.
std::optional<Bytes> Base64UrlDecode(const std::string& text);

/// Decrypts a Web Push message (RFC 8291, aes128gcm), as WebPushKeys.decrypt
/// in Dart. nullopt when it isn't encrypted for these keys, is malformed, or
/// libcrypto (loaded at run time for ECDH and AES-GCM) isn't available.
std::optional<Bytes> Decrypt(const WebPushKeys& keys, const Bytes& body);

}  // namespace awesome_notifications_unifiedpush
