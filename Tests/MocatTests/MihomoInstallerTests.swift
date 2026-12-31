import Foundation
import Testing
@testable import MocatCore

@Test func parsesMihomoVersionOutput() {
    #expect(MihomoInstaller.parseVersionOutput("Mihomo Meta v1.19.35 darwin arm64 with go1.23") == "v1.19.35")
    #expect(MihomoInstaller.parseVersionOutput("Mihomo Meta 1.19.36 darwin arm64 with go1.27.5") == "v1.19.36")
    #expect(MihomoInstaller.parseVersionOutput("v1.18.10") == "v1.18.10")
    #expect(MihomoInstaller.parseVersionOutput("no version here") == nil)
    #expect(MihomoInstaller.parseTagFromReleaseURL(URL(string: "https://github.com/MetaCubeX/mihomo/releases/tag/v1.19.36")!) == "v1.19.36")
}

@Test func selectsPreferredDarwinAsset() {
    let assets = [
        "mihomo-darwin-amd64-v1.19.35.gz",
        "mihomo-darwin-arm64-go120-v1.19.35.gz",
        "mihomo-darwin-arm64-compatible-v1.19.35.gz",
        "mihomo-darwin-arm64-v1.19.35.gz",
    ]
    #expect(MihomoInstaller.selectDarwinAssetName(from: assets, arch: "arm64") == "mihomo-darwin-arm64-v1.19.35.gz")
    #expect(MihomoInstaller.selectDarwinAssetName(from: assets, arch: "amd64") == "mihomo-darwin-amd64-v1.19.35.gz")

    let compatibleOnly = ["mihomo-darwin-arm64-compatible-v1.19.35.gz"]
    #expect(MihomoInstaller.selectDarwinAssetName(from: compatibleOnly, arch: "arm64") == "mihomo-darwin-arm64-compatible-v1.19.35.gz")
}

@Test func comparesSemanticVersions() {
    #expect(MihomoInstaller.isNewerVersion("v1.19.36", than: "v1.19.35"))
    #expect(MihomoInstaller.isNewerVersion("v1.20.0", than: "v1.19.35"))
    #expect(!MihomoInstaller.isNewerVersion("v1.19.35", than: "v1.19.35"))
    #expect(!MihomoInstaller.isNewerVersion("v1.19.34", than: "v1.19.35"))
}

@Test func parsesSHA256DigestsAndChecksums() {
    let hash = String(repeating: "a", count: 64)
    #expect(MihomoInstaller.parseSHA256Digest("sha256:\(hash)") == hash)
    #expect(MihomoInstaller.parseSHA256Digest("md5:\(hash)") == nil)

    let text = """
    \(hash)  mihomo-darwin-arm64-v1.19.36.gz
    \(String(repeating: "b", count: 64))  *mihomo-darwin-amd64-v1.19.36.gz
    """
    #expect(MihomoInstaller.extractSHA256(forAssetName: "mihomo-darwin-arm64-v1.19.36.gz", fromChecksumText: text) == hash)
    #expect(MihomoInstaller.extractSHA256(forAssetName: "missing.gz", fromChecksumText: text) == nil)
}
