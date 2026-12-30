# Signing with Apple

Not done. The build is signed for this Mac only. To let others open it without the steps above:

1. Join the Apple Developer Program: [99 USD a year](https://developer.apple.com/programs/whats-included/). A free account [does not include notarising](https://developer.apple.com/support/compare-memberships/).
2. Create a Developer ID Application certificate.
3. Sign the app with that certificate, the hardened runtime and a secure timestamp.
4. Send the zip to Apple with `xcrun notarytool submit`, then attach the result with `xcrun stapler staple`.
5. Zip the app again and share that zip.

Apple lists [what it checks](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution). Prices and steps checked on 30 December 2026.
