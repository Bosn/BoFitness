# Contributing to BoFit

Maintain the current product contract in docs/PRODUCT_SPEC.md and the English versioned archive in docs/specs/. Keep the original design and first implementation baseline separately. Document new features, changed behavior and bug fixes with acceptance scenarios. For fixes record the trigger, failure, corrected behavior and verification. Describe data compatibility and migrations where applicable.

Write all AGENTS.md files, specs, change records and changelogs in English. Record releases in docs/changes/ and link them from docs/specs/README.md. Generate CHANGELOG.md with python3 scripts/changelog.py and verify with --check. Include maintenance records in the same proposed change as the corresponding code.

Ship all user-facing changes in Simplified Chinese, English, Japanese and Korean, including accessibility names and chart labels. Run python3 scripts/check_localizations.py. Use fictional fixtures in public content. Keep private workout files, exports, simulator data, signing material and build artifacts outside version control.

Follow docs/DESIGN.md for interface work. Build screens from the shared components in App/Design/ and take every color, type style, radius and spacing value from Theme. Change the design contract in the same commit as a token, a shared component or the screen structure.

Build and test on macOS with `swift test`, `scripts/ci/build.sh` and `scripts/ci/ui-tests.sh`. On a host without Xcode, a branch named `work/<topic>` can run the same build, tests and screenshot checks in continuous integration. Report application code as unverified until one of the two has passed, and write the result in the release's verification record in docs/specs/. For a change to a screen, look at the run's screenshots before submitting.

## Publishing updates

`Bosn/BoFitness` has an independent public history. Prepare updates in a checkout of this repository with their matching tests, specifications and change records. Use fictional data for examples and screenshots. Review the exact diff, image metadata, commit identity, tag and release assets before publication.

For every synchronized update, obtain fresh, explicit maintainer confirmation of the destination, reviewed changes and intended actions before pushing a branch or tag, opening a pull request, or publishing a release. Earlier approvals apply only to the named publication. Keep synchronization manual.
