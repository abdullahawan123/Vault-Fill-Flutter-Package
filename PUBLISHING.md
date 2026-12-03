# How to publish vault_fill

**Publishing is permanent.** A version can't be changed or freely deleted
later. To fix a mistake, you publish a newer version.

## First release

1. **Check the biometric lock on a real Android phone and a real iPhone.** Run
   `flutter run` in `example`, turn on "Biometric lock", and fill in a login.
   Try both passing and canceling the check.
2. **Check the license.** Put the owner's name in `LICENSE`.
3. **Run the checks:**

   ```sh
   dart format .
   flutter analyze
   flutter test
   dart pub publish --dry-run
   ```

   Commit and push any changes. Continue only when the last command shows 0
   warnings.
4. **Publish.** This opens a browser to sign in with Google. The account you
   choose becomes the uploader.

   ```sh
   dart pub publish
   ```

5. **Look at the page** at `https://pub.dev/packages/vault_fill`. The score
   appears a little later.

Optional: if you own a website domain, make a verified publisher at
`https://pub.dev/create-publisher`. Then move the package to it on the
package's **Admin** tab.

## Every later release

1. Raise `version` in `pubspec.yaml`. Before 1.0.0, raise the last number for
   fixes (0.1.1) and the middle number for changes that break users' code
   (0.2.0).
2. Describe the change at the top of `CHANGELOG.md`.
3. Repeat steps 3 and 4 above.

If a release is broken, publish a fix. You can also retract the broken version
on the **Admin** tab within 7 days.
