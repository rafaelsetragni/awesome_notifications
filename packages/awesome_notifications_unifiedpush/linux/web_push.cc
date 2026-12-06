#include "web_push.h"

#include <dlfcn.h>
#include <glib.h>

#include <algorithm>
#include <cstring>
#include <type_traits>

namespace awesome_notifications_unifiedpush {

namespace {

/// The few functions of libcrypto the decryption needs, loaded at run time:
/// the app builds without OpenSSL's headers and runs where it isn't installed
/// (the message then waits for the app, which decrypts it in Dart).
struct Crypto {
  void* (*EC_KEY_new_by_curve_name)(int);
  void (*EC_KEY_free)(void*);
  const void* (*EC_KEY_get0_group)(const void*);
  int (*EC_KEY_set_private_key)(void*, const void*);
  void* (*BN_bin2bn)(const unsigned char*, int, void*);
  void (*BN_free)(void*);
  void* (*EC_POINT_new)(const void*);
  void (*EC_POINT_free)(void*);
  int (*EC_POINT_oct2point)(const void*, void*, const unsigned char*, size_t, void*);
  int (*ECDH_compute_key)(void*, size_t, const void*, const void*, void*);
  const void* (*EVP_aes_128_gcm)();
  void* (*EVP_CIPHER_CTX_new)();
  void (*EVP_CIPHER_CTX_free)(void*);
  int (*EVP_DecryptInit_ex)(void*, const void*, void*, const unsigned char*, const unsigned char*);
  int (*EVP_CIPHER_CTX_ctrl)(void*, int, int, void*);
  int (*EVP_DecryptUpdate)(void*, unsigned char*, int*, const unsigned char*, int);
  int (*EVP_DecryptFinal_ex)(void*, unsigned char*, int*);
};

constexpr int kPrime256v1 = 415;  // NID_X9_62_prime256v1
constexpr int kGcmSetTag = 0x11;  // EVP_CTRL_GCM_SET_TAG
constexpr size_t kTagSize = 16;

const Crypto* LoadCrypto() {
  static const Crypto* crypto = []() -> const Crypto* {
    void* library = nullptr;
    for (const char* name : {"libcrypto.so.3", "libcrypto.so"}) {
      library = dlopen(name, RTLD_NOW | RTLD_LOCAL);
      if (library != nullptr) break;
    }
    if (library == nullptr) return nullptr;
    static Crypto loaded;
    bool complete = true;
    auto bind = [&](auto& function, const char* name) {
      void* symbol = dlsym(library, name);
      if (symbol == nullptr) complete = false;
      function = reinterpret_cast<std::remove_reference_t<decltype(function)>>(symbol);
    };
    bind(loaded.EC_KEY_new_by_curve_name, "EC_KEY_new_by_curve_name");
    bind(loaded.EC_KEY_free, "EC_KEY_free");
    bind(loaded.EC_KEY_get0_group, "EC_KEY_get0_group");
    bind(loaded.EC_KEY_set_private_key, "EC_KEY_set_private_key");
    bind(loaded.BN_bin2bn, "BN_bin2bn");
    bind(loaded.BN_free, "BN_free");
    bind(loaded.EC_POINT_new, "EC_POINT_new");
    bind(loaded.EC_POINT_free, "EC_POINT_free");
    bind(loaded.EC_POINT_oct2point, "EC_POINT_oct2point");
    bind(loaded.ECDH_compute_key, "ECDH_compute_key");
    bind(loaded.EVP_aes_128_gcm, "EVP_aes_128_gcm");
    bind(loaded.EVP_CIPHER_CTX_new, "EVP_CIPHER_CTX_new");
    bind(loaded.EVP_CIPHER_CTX_free, "EVP_CIPHER_CTX_free");
    bind(loaded.EVP_DecryptInit_ex, "EVP_DecryptInit_ex");
    bind(loaded.EVP_CIPHER_CTX_ctrl, "EVP_CIPHER_CTX_ctrl");
    bind(loaded.EVP_DecryptUpdate, "EVP_DecryptUpdate");
    bind(loaded.EVP_DecryptFinal_ex, "EVP_DecryptFinal_ex");
    return complete ? &loaded : nullptr;
  }();
  return crypto;
}

Bytes Hmac(const Bytes& key, const Bytes& data) {
  GHmac* hmac = g_hmac_new(G_CHECKSUM_SHA256, key.data(), key.size());
  g_hmac_update(hmac, data.data(), static_cast<gssize>(data.size()));
  Bytes digest(32);
  gsize length = digest.size();
  g_hmac_get_digest(hmac, digest.data(), &length);
  g_hmac_unref(hmac);
  return digest;
}

Bytes Info(const char* label) {
  Bytes info(label, label + std::strlen(label));
  info.push_back(0);
  info.push_back(1);
  return info;
}

/// The ECDH secret of this app's private key and the sender's public key.
std::optional<Bytes> SharedSecret(const Crypto& c, const Bytes& privateKey,
                                  const Bytes& senderKey) {
  void* key = c.EC_KEY_new_by_curve_name(kPrime256v1);
  if (key == nullptr) return std::nullopt;
  std::optional<Bytes> secret;
  void* number = c.BN_bin2bn(privateKey.data(), static_cast<int>(privateKey.size()), nullptr);
  const void* group = c.EC_KEY_get0_group(key);
  void* point = group ? c.EC_POINT_new(group) : nullptr;
  if (number != nullptr && point != nullptr && c.EC_KEY_set_private_key(key, number) == 1 &&
      c.EC_POINT_oct2point(group, point, senderKey.data(), senderKey.size(), nullptr) == 1) {
    Bytes shared(32);
    if (c.ECDH_compute_key(shared.data(), shared.size(), point, key, nullptr) == 32)
      secret = std::move(shared);
  }
  if (point != nullptr) c.EC_POINT_free(point);
  if (number != nullptr) c.BN_free(number);
  c.EC_KEY_free(key);
  return secret;
}

std::optional<Bytes> OpenRecord(const Crypto& c, const Bytes& key, const Bytes& nonce,
                                const uint8_t* record, size_t size) {
  if (size < kTagSize + 1) return std::nullopt;
  void* context = c.EVP_CIPHER_CTX_new();
  if (context == nullptr) return std::nullopt;
  size_t cipherSize = size - kTagSize;
  Bytes plain(cipherSize + 16);
  Bytes tag(record + cipherSize, record + size);
  int written = 0;
  int last = 0;
  bool opened =
      c.EVP_DecryptInit_ex(context, c.EVP_aes_128_gcm(), nullptr, key.data(), nonce.data()) == 1 &&
      c.EVP_CIPHER_CTX_ctrl(context, kGcmSetTag, static_cast<int>(kTagSize), tag.data()) == 1 &&
      c.EVP_DecryptUpdate(context, plain.data(), &written, record,
                          static_cast<int>(cipherSize)) == 1 &&
      c.EVP_DecryptFinal_ex(context, plain.data() + written, &last) == 1;
  c.EVP_CIPHER_CTX_free(context);
  if (!opened) return std::nullopt;
  plain.resize(static_cast<size_t>(written + last));
  return plain;
}

}  // namespace

bool Available() { return LoadCrypto() != nullptr; }

std::optional<Bytes> Base64UrlDecode(const std::string& text) {
  std::string standard = text;
  for (char& ch : standard) {
    if (ch == '-') ch = '+';
    if (ch == '_') ch = '/';
  }
  while (!standard.empty() && standard.back() == '=') standard.pop_back();
  for (char ch : standard) {
    if (!g_ascii_isalnum(ch) && ch != '+' && ch != '/') return std::nullopt;
  }
  if (standard.size() % 4 == 1) return std::nullopt;
  standard.append((4 - standard.size() % 4) % 4, '=');
  gsize length = 0;
  guchar* decoded = g_base64_decode(standard.c_str(), &length);
  Bytes bytes(decoded, decoded + length);
  g_free(decoded);
  return bytes;
}

std::optional<Bytes> Decrypt(const WebPushKeys& keys, const Bytes& body) {
  const Crypto* crypto = LoadCrypto();
  if (crypto == nullptr || keys.privateKey.size() != 32 || keys.publicKey.size() != 65 ||
      keys.authSecret.size() != 16 || body.size() < 21)
    return std::nullopt;
  Bytes salt(body.begin(), body.begin() + 16);
  uint32_t recordSize = (uint32_t{body[16]} << 24) | (uint32_t{body[17]} << 16) |
                        (uint32_t{body[18]} << 8) | uint32_t{body[19]};
  size_t idLength = body[20];
  if (recordSize < 18 || body.size() < 21 + idLength || idLength != 65) return std::nullopt;
  Bytes senderKey(body.begin() + 21, body.begin() + 21 + static_cast<long>(idLength));

  auto shared = SharedSecret(*crypto, keys.privateKey, senderKey);
  if (!shared) return std::nullopt;
  Bytes prkKey = Hmac(keys.authSecret, *shared);
  Bytes keyInfo = Info("WebPush: info");
  keyInfo.pop_back();  // "WebPush: info" 0x00 ua_public as_public 0x01
  keyInfo.insert(keyInfo.end(), keys.publicKey.begin(), keys.publicKey.end());
  keyInfo.insert(keyInfo.end(), senderKey.begin(), senderKey.end());
  keyInfo.push_back(1);
  Bytes ikm = Hmac(prkKey, keyInfo);
  Bytes prk = Hmac(salt, ikm);
  Bytes cek = Hmac(prk, Info("Content-Encoding: aes128gcm"));
  cek.resize(16);
  Bytes baseNonce = Hmac(prk, Info("Content-Encoding: nonce"));
  baseNonce.resize(12);

  size_t start = 21 + idLength;
  if (start >= body.size()) return std::nullopt;
  Bytes plain;
  for (uint64_t index = 0; start < body.size(); start += recordSize, index++) {
    size_t end = std::min<size_t>(start + recordSize, body.size());
    bool last = end == body.size();
    Bytes nonce = baseNonce;
    for (int i = 0; i < 6; i++) nonce[11 - i] ^= static_cast<uint8_t>((index >> (8 * i)) & 0xff);
    auto record = OpenRecord(*crypto, cek, nonce, body.data() + start, end - start);
    if (!record) return std::nullopt;
    long delimiter = static_cast<long>(record->size()) - 1;
    while (delimiter >= 0 && (*record)[delimiter] == 0) delimiter--;
    if (delimiter < 0 || (*record)[delimiter] != (last ? 2 : 1)) return std::nullopt;
    plain.insert(plain.end(), record->begin(), record->begin() + delimiter);
  }
  return plain;
}

}  // namespace awesome_notifications_unifiedpush
