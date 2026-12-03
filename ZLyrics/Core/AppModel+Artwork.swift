// ZLyrics · MPL-2.0

import SwiftUI
import LyricsService

/// A sharper cover than the player's, from the iTunes catalogue (see ArtworkLookup).
extension AppModel {
    func fetchHiResArtwork(for track: NowPlayingTrack) {
        artworkTask = Task { [weak self] in
            // The player's own cover can come a moment after the track; it is the reference.
            for _ in 0..<12 {
                try? await Task.sleep(for: .milliseconds(250))
                if self?.player.artwork != nil { break }
            }
            guard let self, !Task.isCancelled, self.track?.id == track.id else { return }
            let source = self.player.artwork
            let sourcePixels = source.map(ArtworkMatch.pixelWidth) ?? 0
            NSLog("ZLyrics artwork: player gives \(sourcePixels) px")
            // Sharp enough already: the player's cover is always the right one.
            if sourcePixels >= 600 { return }
            let romanised = searchInfo(title: track.title, artist: track.artist)
            var title = romanised.title
            if let original = await TitleLookup.originalTitle(title: romanised.title, artist: romanised.artist, duration: track.duration) {
                title = original
            }
            // Only the release whose cover looks like the player's (see ArtworkLookup).
            guard let image = await ArtworkLookup.cover(title: title, artist: romanised.artist, duration: track.duration,
                                                        reference: self.player.artwork ?? source),
                  !Task.isCancelled, self.track?.id == track.id else { return }
            self.hiResArtwork = image
            self.artworkAccent = ArtworkColor.accent(from: image)
        }
    }
}
