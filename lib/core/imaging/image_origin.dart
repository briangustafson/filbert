/// Where an image came from. Stored by name in `images.source`.
///
/// [derived]: rendered by Filbert from another photo with viewing aids
/// (m2-design §4.3). [googlePhotos]: picked in Google Photos on the Mac
/// (m3-design §9).
enum ImageOrigin { camera, device, derived, googlePhotos }
