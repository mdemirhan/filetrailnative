// What is drawn behind pictures in the Previews view and the viewer
import Foundation

/// What is drawn behind pictures, one setting for the app shared by the Previews view and the viewer: the window's own
/// background, a neutral grey, or black. Neutral grey is 18% grey, the same in light and dark, so a picture is judged
/// against the same grey whatever the appearance.
public enum PictureBackground: String, Codable, CaseIterable, Sendable { case window, neutralGrey, black }
