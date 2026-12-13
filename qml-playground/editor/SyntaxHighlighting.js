.pragma library

function isDarkBackground(color) {
  // Perceived brightness of the actual editor surface in sRGB.
  return 0.2126 * color.r + 0.7152 * color.g + 0.0722 * color.b < 0.5;
}
