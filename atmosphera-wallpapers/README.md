# Atmosphera Wallpapers

Install and enable the plugin, then choose **Atmosphera Wallpapers** in the
Wallpaper panel's source menu. Filter the collection by title or author.
Select a picture to download it to your wallpaper folder and apply it after
its SHA-256 matches the index. A mismatch is not saved. The star applies and
favorites a verified wallpaper, or removes an existing favorite without
applying it. When appearances are linked and the favorite belongs to the
other appearance, starring applies it and updates the favorite instead.

Requires Atmosphera 0.15.0 or later with verified wallpaper downloads. The plugin
fetches from the [Atmosphera Wallpapers repository][pictures] and uses no
account credentials. Each picture has its own license in the index.

The collection uses `index.json` with `version: 1` and a `pictures` array.
Each row has `id`, `title`, `author`, `license`, `sourceUrl`, `file`,
`thumbnail`, `width`, `height`, and `sha256`. IDs use ASCII letters, digits,
hyphens, or underscores, begin with a letter or digit, and are unique without
regard to case. `file` is `pictures/<id>.<ext>`; the allowed extensions are
AVIF, BMP, GIF, HEIC, HEIF, JPEG, JPG, JXL, PNG, TIF, TIFF, and WebP, ignoring
case. `thumbnail` is `thumbnails/<id>.jpg`. Titles, authors and licenses must
not be blank. `sourceUrl` is an HTTP(S) URL; dimensions are positive safe
integers. Set `sha256` to the 64 hex digits of the original full-size file's
SHA-256. An invalid row or duplicate ID rejects the entire index.
If the index is missing or has no pictures, the panel shows an empty collection.

From the catalog root in the test VM:

```sh
QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qmltestrunner -input tests/atmosphera-wallpapers
```

[pictures]: https://github.com/atmosphera-dev/atmosphera-wallpapers
