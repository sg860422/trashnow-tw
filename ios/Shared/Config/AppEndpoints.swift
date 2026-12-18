import Foundation

public enum AppConfig {
    /// Shared App Group identifier used by Main App, Home/Lock Screen Widgets, and Live Activities.
    public static let appGroupID = "group.com.trashnow.app"

    /// Free GitHub Pages static CDN base URL (automatically refreshed weekly by GitHub Actions).
    public static let staticBaseURL: URL? = URL(string: "https://sg860422.github.io/trashnow-tw")

    /// Free Cloudflare Workers proxy base URL for live GPS & NCDR typhoon alerts.
    public static let workerBaseURL: URL? = nil // e.g. URL(string: "https://trashnow-live-proxy.<account>.workers.dev")

    /// Default conservative buffer (minutes) before scheduled arrival so users never miss the truck.
    public static let defaultBufferMinutes = 3

    /// Default advance reminder minutes before truck arrival.
    public static let defaultReminderMinutes = 10

    /// Polling interval (seconds) when viewing live map within the active collection window.
    public static let livePollIntervalSeconds: TimeInterval = 30
}
