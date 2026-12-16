/// Songs queued to play next, at most five.
public struct Playlist {
  /// The most songs it queues.
  public static let limit = 5
  var songs: [String] = []

  /// An empty playlist.
  public init() {}

  // snippet: playlist
  /// Queues `song`, unless the playlist is full.
  public mutating func add(_ song: String) {
    if songs.count <= Playlist.limit {
      songs.append(song)
    }
  }

  /// Takes `song` out of the queue.
  public mutating func remove(_ song: String) {
    if let at = songs.firstIndex(of: song) {
      songs.remove(at: at)
    }
  }

  /// How many songs are queued.
  public var count: Int { songs.count }
  // end snippet
}

// snippet: playlist-change
/// One thing a listener does to the playlist.
public enum PlaylistChange {
  case add(String)
  case remove(String)

  /// Does this to `playlist`.
  public func apply(to playlist: inout Playlist) {
    switch self {
    case .add(let song): playlist.add(song)
    case .remove(let song): playlist.remove(song)
    }
  }
}
// end snippet
