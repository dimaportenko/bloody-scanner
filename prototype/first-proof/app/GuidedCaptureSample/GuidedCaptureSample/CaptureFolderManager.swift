/*
See the LICENSE.txt file for this sample’s licensing information.

Abstract:
A class to support the creation, listing, and filename support of a
 capture folder in the Documents directory which will contain three
 subdirectories --- one for images, one for reconstruction checkpoint,
 and one for the created model.
*/

import Foundation
import RealityKit
import SwiftUI
import UIKit
import os

private let logger = Logger(subsystem: GuidedCaptureSampleApp.subsystem,
                            category: "CaptureFolderManager")

@Observable
class CaptureFolderManager {
    enum Error: Swift.Error {
        case notFileUrl
        case creationFailed
        case alreadyExists
        case invalidShotUrl
    }

    // The app's documents folder that includes captures from all sessions.
    let appDocumentsFolder: URL = URL.documentsDirectory

    // Top-level capture directory that contains imagesFolder, checkpointFolder, and modelsFolder.
    // Automatically created at init() with timestamp.
    let captureFolder: URL

    // Subdirectory of captureFolder to store the images.
    let imagesFolder: URL

    // Subdirectory of captureFolder to store the reconstruction checkpoint.
    let checkpointFolder: URL

    // Subdirectory of captureFolder to store the created model.
    let modelsFolder: URL

    static let imagesFolderName = "Images/"

    init() throws {
        guard let newFolder = CaptureFolderManager.createNewCaptureDirectory() else {
            throw Error.creationFailed
        }
        captureFolder = newFolder

        // Create the subdirectories
        imagesFolder = newFolder.appendingPathComponent(Self.imagesFolderName)
        try CaptureFolderManager.createDirectoryRecursively(imagesFolder)

        checkpointFolder = newFolder.appendingPathComponent("Checkpoint/")
        try CaptureFolderManager.createDirectoryRecursively(checkpointFolder)

        modelsFolder = newFolder.appendingPathComponent("Models/")
        try CaptureFolderManager.createDirectoryRecursively(modelsFolder)
    }

    func imageStats() -> (count: Int, bytes: Int) {
        let files = (try? FileManager.default.contentsOfDirectory(at: imagesFolder, includingPropertiesForKeys: [.fileSizeKey])) ?? []
        let sizes = files.filter { ["heic", "jpg", "jpeg", "png"].contains($0.pathExtension.lowercased()) }
            .map { (try? $0.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0 }
        return (sizes.count, sizes.reduce(0, +))
    }

    // - MARK: Private interface below.

    // Creates a new capture directory based on the current timestamp in the top level Documents
    // folder. Otherwise, returns nil on failure.
    // Contains Images and Checkpoint subdirectories.
    //
    // - Returns: the created folder's file URL, else nil on error.
    private static func createNewCaptureDirectory() -> URL? {
        // Set the Info.plist to allow sharing so the app documents directory is visible
        // from the Files app for viewing, deleting, and sharing with AirDrop, Mail, iCloud, etc to move
        // the folder to the engine macOS platform.
        // PROTOTYPE: no colons, so the folder name is safe on the Mac.
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        let timestamp = formatter.string(from: Date())
        let newCaptureDir = URL.documentsDirectory
            .appendingPathComponent(timestamp, isDirectory: true)

        logger.log("Creating capture path: \"\(String(describing: newCaptureDir))\"")
        let capturePath = newCaptureDir.path
        do {
            try FileManager.default.createDirectory(atPath: capturePath,
                                                    withIntermediateDirectories: true)
        } catch {
            logger.error("Failed to create capturepath=\"\(capturePath)\" error=\(String(describing: error))")
            return nil
        }
        var isDir: ObjCBool = false
        let exists = FileManager.default.fileExists(atPath: capturePath, isDirectory: &isDir)
        guard exists && isDir.boolValue else {
            return nil
        }

        return newCaptureDir
    }

    // Creates all path components until it exists, else throws.
    // Throws if the file already exists as well.
    private static func createDirectoryRecursively(_ outputDir: URL) throws {
        guard outputDir.isFileURL else {
            throw CaptureFolderManager.Error.notFileUrl
        }
        let expandedPath = outputDir.path
        var isDirectory: ObjCBool = false

        guard !FileManager.default.fileExists(atPath: outputDir.path, isDirectory: &isDirectory) else {
            logger.error("File already exists at \(expandedPath, privacy: .private)")
            throw CaptureFolderManager.Error.alreadyExists
        }

        logger.log("Creating dir recursively: \"\(expandedPath, privacy: .private)\"")
        try FileManager.default.createDirectory(atPath: expandedPath,
                               withIntermediateDirectories: true)

        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: expandedPath, isDirectory: &isDir) && isDir.boolValue else {
            logger.error("Dir \"\(expandedPath, privacy: .private)\" doesn't exist after creation!")
            throw CaptureFolderManager.Error.creationFailed
        }
        logger.log("... success creating dir.")
    }

    // What is appended in front of the capture id to get a file basename.
    private static let imageStringPrefix = "IMG_"
    private static let heicImageExtension = "HEIC"
}

/// PROTOTYPE: one text line per event, in `log.txt` beside the images. Lines written outside a capture go to
/// `Documents/launch.log`. Everything is echoed to stderr for `devicectl ... --console`.
@MainActor
enum CaptureLog {
    static var file: URL?
    static let commit = Bundle.main.object(forInfoDictionaryKey: "GitCommit") as? String ?? "?"

    static func log(_ message: String) {
        let line = Data("\(Date().ISO8601Format(.iso8601(timeZone: .gmt, includingFractionalSeconds: true))) \(message)\n".utf8)
        FileHandle.standardError.write(line)
        let url = file ?? URL.documentsDirectory.appendingPathComponent("launch.log")
        if let handle = try? FileHandle(forWritingTo: url) {
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: line)
            try? handle.close()
        } else {
            try? line.write(to: url)
        }
    }

    static func logDevice() {
        for line in deviceSummary { log(line) }
        log("free disk \(freeDiskMB) MB, available memory \(os_proc_available_memory() / 1_000_000) MB, thermal \(thermal)")
    }

    static var deviceSummary: [String] {
        var system = utsname()
        uname(&system)
        let model = withUnsafeBytes(of: &system.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        let limits = PhotogrammetrySession.limits
        return ["commit \(commit)",
                "\(model), iOS \(UIDevice.current.systemVersion)",
                "capture supported \(ObjectCaptureSession.isSupported)",
                "reconstruction supported \(PhotogrammetrySession.isSupported)",
                "limits \(limits.maximumNumberOfInputImages) images, \(limits.maximumInputImageDimension) px"]
    }

    static var freeDiskMB: Int {
        let values = try? URL.documentsDirectory.resourceValues(forKeys: [.volumeAvailableCapacityKey])
        return (values?.volumeAvailableCapacity ?? 0) / 1_000_000
    }

    static var thermal: String {
        switch ProcessInfo.processInfo.thermalState {
            case .nominal: "nominal"
            case .fair: "fair"
            case .serious: "serious"
            case .critical: "critical"
            @unknown default: "unknown"
        }
    }
}
