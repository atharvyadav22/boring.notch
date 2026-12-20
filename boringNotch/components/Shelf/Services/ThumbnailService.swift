//
//  ThumbnailService.swift
//  boringNotch
//
//  Created by Alexander on 2025-10-07.
//

import Foundation
import AppKit
import QuickLookThumbnailing
import UniformTypeIdentifiers

private final class CachedThumbnail: NSObject {
    let key: String
    let image: NSImage

    init(key: String, image: NSImage) {
        self.key = key
        self.image = image
    }
}

private final class ThumbnailCacheEvictionDelegate: NSObject, NSCacheDelegate {
    func cache(_ cache: NSCache<AnyObject, AnyObject>, willEvictObject obj: Any) {
        guard let entry = obj as? CachedThumbnail else { return }
        let key = entry.key
        Task {
            await ThumbnailService.shared.pruneEvictedKey(key)
        }
    }
}

actor ThumbnailService {
    static let shared = ThumbnailService()

    private let evictionDelegate = ThumbnailCacheEvictionDelegate()
    private lazy var cache: NSCache<NSString, CachedThumbnail> = {
        let cache = NSCache<NSString, CachedThumbnail>()
        cache.countLimit = 40
        cache.totalCostLimit = 8 * 1024 * 1024
        cache.delegate = evictionDelegate
        return cache
    }()
    private var cacheKeys: Set<String> = []
    private var pendingRequests: [String: Task<NSImage?, Never>] = [:]
    private let thumbnailGenerator = QLThumbnailGenerator.shared

    private init() {}
    
    func thumbnail(for url: URL, size: CGSize) async -> NSImage? {
        let cacheKey = "\(url.path)_\(size.width)x\(size.height)"
        
        if let cached = cache.object(forKey: cacheKey as NSString) {
            return cached.image
        }
        
        if let pending = pendingRequests[cacheKey] {
            return await pending.value
        }
        
        let task = Task<NSImage?, Never> {
            let thumbnail = await generateQuickLookThumbnail(for: url, size: size)
            if let thumbnail = thumbnail {
                let cost = thumbnail.cgImage(forProposedRect: nil, context: nil, hints: nil)
                    .map { $0.bytesPerRow * $0.height } ?? 0
                cache.setObject(CachedThumbnail(key: cacheKey, image: thumbnail), forKey: cacheKey as NSString, cost: cost)
                cacheKeys.insert(cacheKey)
            }
            pendingRequests[cacheKey] = nil
            return thumbnail
        }
        
        pendingRequests[cacheKey] = task
        return await task.value
    }
    
    func clearCache() {
        cache.removeAllObjects()
        cacheKeys.removeAll()
    }
    
    func clearCache(for url: URL) {
        let matchingKeys = cacheKeys.filter { $0.hasPrefix(url.path) }
        for key in matchingKeys {
            cache.removeObject(forKey: key as NSString)
            cacheKeys.remove(key)
        }
    }

    fileprivate func pruneEvictedKey(_ key: String) {
        if cache.object(forKey: key as NSString) == nil {
            cacheKeys.remove(key)
        }
    }
    
    // MARK: - Private Methods
    
    private func generateQuickLookThumbnail(for url: URL, size: CGSize) async -> NSImage? {
        let scale = await MainActor.run { NSScreen.main?.backingScaleFactor ?? 2.0 }
        
        return await url.accessSecurityScopedResource { scopedURL in
            NSLog("🔐 ThumbnailService: obtaining security scope for \(scopedURL.path)")
            let request = QLThumbnailGenerator.Request(
                fileAt: scopedURL,
                size: size,
                scale: scale,
                representationTypes: .all
            )
            request.iconMode = true

            return await withCheckedContinuation { (continuation: CheckedContinuation<NSImage?, Never>) in
                thumbnailGenerator.generateBestRepresentation(for: request) { representation, error in
                    if let rep = representation {
                        NSLog("🔍 ThumbnailService: generated thumbnail for \(scopedURL.path)")
                        continuation.resume(returning: rep.nsImage)
                    } else {
                        if let err = error { 
                            NSLog("⚠️ ThumbnailService: thumbnail error for \(scopedURL.path): \(err.localizedDescription)") 
                        }
                        continuation.resume(returning: nil)
                    }
                }
            }
        }
    }
}

// MARK: - Extensions

extension QLThumbnailRepresentation {
    var nsImage: NSImage {
        return NSImage(cgImage: self.cgImage, size: self.cgImage.size)
    }
}

extension CGImage {
    var size: NSSize {
        return NSSize(width: self.width, height: self.height)
    }
}
