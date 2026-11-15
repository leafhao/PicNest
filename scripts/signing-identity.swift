import Foundation
import Security
import CryptoKit

let requested = CommandLine.arguments.dropFirst().first ?? ""
let query: [String: Any] = [kSecClass as String: kSecClassIdentity,
                          kSecReturnRef as String: true,
                          kSecMatchLimit as String: kSecMatchLimitAll]
var items: CFTypeRef?
let status = SecItemCopyMatching(query as CFDictionary, &items)
guard status == errSecSuccess, let identities = items as? [SecIdentity] else {
    fputs("未找到可用的开发签名身份。\n", stderr); exit(1)
}
for identity in identities {
    var certificate: SecCertificate?
    guard SecIdentityCopyCertificate(identity, &certificate) == errSecSuccess, let certificate else { continue }
    var commonName: CFString?
    SecCertificateCopyCommonName(certificate, &commonName)
    let name = (commonName as String?) ?? ""
    guard name.hasPrefix("Apple Development:") else { continue }
    let fingerprint = Insecure.SHA1.hash(data: SecCertificateCopyData(certificate) as Data).map { String(format: "%02X", $0) }.joined()
    guard requested.isEmpty || requested.uppercased() == fingerprint || requested == name else { continue }
    var trust: SecTrust?
    let policies = [SecPolicyCreateWithProperties(kSecPolicyAppleCodeSigning, nil)!, SecPolicyCreateRevocation(kSecRevocationUseAnyAvailableMethod)!]
    guard SecTrustCreateWithCertificates(certificate, policies as CFArray, &trust) == errSecSuccess, let trust else { continue }
    var error: CFError?
    guard SecTrustEvaluateWithError(trust, &error) else { continue }
    print(fingerprint)
    exit(0)
}
fputs("未找到通过系统信任校验的 Apple Development 证书。证书可能已吊销或过期，请通过 LEAFIMAGE_SIGN_IDENTITY 指定有效证书。\n", stderr)
exit(1)
