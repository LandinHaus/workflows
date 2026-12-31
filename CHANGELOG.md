# Changelog

## [0.22.0](https://github.com/LandinHaus/workflows/compare/v0.21.0...v0.22.0) (2026-12-31)


### Features

* **pages:** add an input that lets search engines index named pages of main ([#160](https://github.com/LandinHaus/workflows/issues/160)) ([4e21d79](https://github.com/LandinHaus/workflows/commit/4e21d799f3ec4d8b55c8ced353b967427cd27769))

## [0.21.0](https://github.com/LandinHaus/workflows/compare/v0.20.1...v0.21.0) (2026-12-30)


### Features

* **settings:** keep the merge queue of main in the settings file ([#157](https://github.com/LandinHaus/workflows/issues/157)) ([ab9d774](https://github.com/LandinHaus/workflows/commit/ab9d7741ad1ae4b39e10dc792b2da68f4be59a21))

## [0.20.1](https://github.com/LandinHaus/workflows/compare/v0.20.0...v0.20.1) (2026-12-26)


### Bug fixes

* **ci:** a failed GitHub read stops the drift, title and body steps ([#152](https://github.com/LandinHaus/workflows/issues/152)) ([0f029ac](https://github.com/LandinHaus/workflows/commit/0f029acc704c7e3d67c906d90d8d88fe64bd2c72))
* **release:** publish a release when the next release pull request fails to open ([#153](https://github.com/LandinHaus/workflows/issues/153)) ([533f5bb](https://github.com/LandinHaus/workflows/commit/533f5bb2d56e7af796625686ca935495605288f3))

## [0.20.0](https://github.com/LandinHaus/workflows/compare/v0.19.0...v0.20.0) (2026-12-25)


### ⚠ BREAKING CHANGES

* **pin-auto-merge:** remove the pin auto-merge workflow ([#146](https://github.com/LandinHaus/workflows/issues/146))
* **gates:** remove the site gates that no caller uses ([#147](https://github.com/LandinHaus/workflows/issues/147))

### Features

* **codeql:** add an input that checks all languages on one runner ([#148](https://github.com/LandinHaus/workflows/issues/148)) ([fb1d674](https://github.com/LandinHaus/workflows/commit/fb1d67425d5a370f696bbd2a255adb9aa4b282c4))
* **gates:** remove the site gates that no caller uses ([#147](https://github.com/LandinHaus/workflows/issues/147)) ([d6147cc](https://github.com/LandinHaus/workflows/commit/d6147cc347094d560c842ab95793118ef6c1f07e))
* **pin-auto-merge:** remove the pin auto-merge workflow ([#146](https://github.com/LandinHaus/workflows/issues/146)) ([de702a2](https://github.com/LandinHaus/workflows/commit/de702a2c288806109f7b88406f39bc144fd40bdf))

## [0.19.0](https://github.com/LandinHaus/workflows/compare/v0.18.1...v0.19.0) (2026-12-24)


### Features

* **settings:** restrict who creates release tags in nine repositories ([#141](https://github.com/LandinHaus/workflows/issues/141)) ([f03e959](https://github.com/LandinHaus/workflows/commit/f03e959df7423168e6f3e8870ac24e7c55b66ea9))


### Documentation

* **conventions:** match the handbook on owner merges, new repositories and ticket size ([#139](https://github.com/LandinHaus/workflows/issues/139)) ([9b27e28](https://github.com/LandinHaus/workflows/commit/9b27e28d6fed6891f47c69694de7a118db796a18))

## [0.18.1](https://github.com/LandinHaus/workflows/compare/v0.18.0...v0.18.1) (2026-12-22)


### Bug fixes

* **settings:** the plan reports a ruleset bypass actor added by hand ([#134](https://github.com/LandinHaus/workflows/issues/134)) ([84165b6](https://github.com/LandinHaus/workflows/commit/84165b657fc4d9ab4309dd1f76d9601d24fe9dad))

## [0.18.0](https://github.com/LandinHaus/workflows/compare/v0.17.0...v0.18.0) (2026-12-22)


### Features

* **failure-issue:** a failed release run on main opens an issue ([#127](https://github.com/LandinHaus/workflows/issues/127)) ([c0790eb](https://github.com/LandinHaus/workflows/commit/c0790ebe02f163262ffe1fc97d5e188ec5cfbb71))


### Bug fixes

* **ci:** a push keeps a pending weekly run, and the body check names the rerun ([#129](https://github.com/LandinHaus/workflows/issues/129)) ([5997bc0](https://github.com/LandinHaus/workflows/commit/5997bc0915e01829637cd4ae3d5b5bfc7c164e13))
* **failure-issue:** a rerun changes no issue ([#125](https://github.com/LandinHaus/workflows/issues/125)) ([a98a858](https://github.com/LandinHaus/workflows/commit/a98a8581f3096f533c4d6653551bc9fd76b207d8))
* **failure-issue:** a timed-out job counts as a failed run ([#131](https://github.com/LandinHaus/workflows/issues/131)) ([e87c4d3](https://github.com/LandinHaus/workflows/commit/e87c4d38018a53c6a90277c5f683fbc8de1ef9eb))

## [0.17.0](https://github.com/LandinHaus/workflows/compare/v0.16.0...v0.17.0) (2026-12-21)


### ⚠ BREAKING CHANGES

* **release:** the release token asks for the Workflows permission, which create-a-release needs after main changed a workflow ([#122](https://github.com/LandinHaus/workflows/issues/122))
* **gates:** dependency review and the title check run in the static job, the title is checked in a merge group, and a failed scheduled run opens one issue ([#119](https://github.com/LandinHaus/workflows/issues/119))

### Features

* **gates:** dependency review and the title check run in the static job, the title is checked in a merge group, and a failed scheduled run opens one issue ([#119](https://github.com/LandinHaus/workflows/issues/119)) ([1bc6bec](https://github.com/LandinHaus/workflows/commit/1bc6bec7b6e63cc7c9b1a49154b49c1c100d5cb9))


### Bug fixes

* **release:** the release token asks for the Workflows permission, which create-a-release needs after main changed a workflow ([#122](https://github.com/LandinHaus/workflows/issues/122)) ([d8ac34b](https://github.com/LandinHaus/workflows/commit/d8ac34bc09588b3db1ac715c43f313d8eb686b9d))
* **settings:** every fork pull request from an outside contributor waits for approval, on every repository of the five owners ([#114](https://github.com/LandinHaus/workflows/issues/114)) ([8956193](https://github.com/LandinHaus/workflows/commit/8956193597fb184f7ab60588533b4bb045aa565a))

## [0.16.0](https://github.com/LandinHaus/workflows/compare/v0.15.0...v0.16.0) (2026-12-20)


### Features

* **settings:** manage the settings of the five owners as code ([#107](https://github.com/LandinHaus/workflows/issues/107)) ([fc99c9c](https://github.com/LandinHaus/workflows/commit/fc99c9c223d78e053ee896e6adc93df51d827587))
* **settings:** rulesets for the generated release refs of CedarLoom/cedarloom ([#111](https://github.com/LandinHaus/workflows/issues/111)) ([1d31aab](https://github.com/LandinHaus/workflows/commit/1d31aab1a0ec9ed4ec8ac644008f74d53221ba74))


### Bug fixes

* **settings:** organization repositories read the organization allowlist, and the plan reads merge settings ([#108](https://github.com/LandinHaus/workflows/issues/108)) ([a8d95e0](https://github.com/LandinHaus/workflows/commit/a8d95e09d5fa056d154e7445840ffb109ab14a77))


### Documentation

* **templates:** the Summary of a pull request shows a Before | After table ([#113](https://github.com/LandinHaus/workflows/issues/113)) ([eeb9e7a](https://github.com/LandinHaus/workflows/commit/eeb9e7a664364851a649ac6e7e29bade6a993567))

## [0.15.0](https://github.com/LandinHaus/workflows/compare/v0.14.2...v0.15.0) (2026-12-19)


### ⚠ BREAKING CHANGES

* **gates:** drop checks with no real catch, skip pull request jobs on other events ([#104](https://github.com/LandinHaus/workflows/issues/104))

### Features

* **gates:** restore actionlint and the em dash and emoji check in one job ([#105](https://github.com/LandinHaus/workflows/issues/105)) ([54256ba](https://github.com/LandinHaus/workflows/commit/54256bad5c3e09f1374d5f2ac38129836b7bb81c))


### Refactoring

* **gates:** drop checks with no real catch, skip pull request jobs on other events ([#104](https://github.com/LandinHaus/workflows/issues/104)) ([14df4ae](https://github.com/LandinHaus/workflows/commit/14df4aef917f46751cce5869173312c5f395c112))

## [0.14.2](https://github.com/LandinHaus/workflows/compare/v0.14.1...v0.14.2) (2026-12-18)


### Documentation

* **ci-conventions:** no CI rerun on edits, caches outside publishing ([#99](https://github.com/LandinHaus/workflows/issues/99)) ([b86e1a0](https://github.com/LandinHaus/workflows/commit/b86e1a0dca75278f605c88758ff1267a14c458f9))

## [0.14.1](https://github.com/LandinHaus/workflows/compare/v0.14.0...v0.14.1) (2026-12-18)


### Bug fixes

* **pin-auto-merge:** auto-merge only minor and patch pin updates that Dependabot alone made ([#97](https://github.com/LandinHaus/workflows/issues/97)) ([5af61e4](https://github.com/LandinHaus/workflows/commit/5af61e406bea1413045112d31f6805b9b7b7330b))


### Documentation

* **ci-conventions:** worker tokens carry the workflow scope ([#96](https://github.com/LandinHaus/workflows/issues/96)) ([1fb87fa](https://github.com/LandinHaus/workflows/commit/1fb87fa6a6072a94c51fe1ce91f27eb6f5fb4907))

## [0.14.0](https://github.com/LandinHaus/workflows/compare/v0.13.3...v0.14.0) (2026-12-18)


### Features

* **publish-npm:** skip packages that are not on npm yet, install without a lockfile ([#93](https://github.com/LandinHaus/workflows/issues/93)) ([63955da](https://github.com/LandinHaus/workflows/commit/63955da8212c260c7269c378fa945fa40b215139))

## [0.13.3](https://github.com/LandinHaus/workflows/compare/v0.13.2...v0.13.3) (2026-12-18)


### Documentation

* **release-pr:** never gate CodeQL on a light release pull request ([#91](https://github.com/LandinHaus/workflows/issues/91)) ([9080aab](https://github.com/LandinHaus/workflows/commit/9080aab3429e707eb1e646667a981a778337f5b1))

## [0.13.2](https://github.com/LandinHaus/workflows/compare/v0.13.1...v0.13.2) (2026-12-18)


### Bug fixes

* **release-pr:** full CI for unusual file names, prereleases and unreadable configs ([#89](https://github.com/LandinHaus/workflows/issues/89)) ([6acce4b](https://github.com/LandinHaus/workflows/commit/6acce4bfa374096e62ab2574cbc4d27348df2008))

## [0.13.1](https://github.com/LandinHaus/workflows/compare/v0.13.0...v0.13.1) (2026-12-18)


### Documentation

* **templates:** ask for before and after screenshots of a UI change in the summary ([#87](https://github.com/LandinHaus/workflows/issues/87)) ([c3f7c65](https://github.com/LandinHaus/workflows/commit/c3f7c655d5c044f1018cf503811b80c26f4cc87f))

## [0.13.0](https://github.com/LandinHaus/workflows/compare/v0.12.0...v0.13.0) (2026-12-18)


### Features

* **release-pr:** light CI for release pull requests that change only versions ([#85](https://github.com/LandinHaus/workflows/issues/85)) ([1e7205a](https://github.com/LandinHaus/workflows/commit/1e7205a61f8c7a2ef0a6c4ef1e5160bf0e991e58))

## [0.12.0](https://github.com/LandinHaus/workflows/compare/v0.11.2...v0.12.0) (2026-12-18)


### ⚠ BREAKING CHANGES

* **gates:** four-section pull request template and pr-body headings ([#81](https://github.com/LandinHaus/workflows/issues/81))

### Features

* **gates:** four-section pull request template and pr-body headings ([#81](https://github.com/LandinHaus/workflows/issues/81)) ([8ad61ad](https://github.com/LandinHaus/workflows/commit/8ad61ad09755c60b1b6d4eab8e0349a2766825dc))
* ship tsconfig-standard as the package @landinhaus/workflows ([#84](https://github.com/LandinHaus/workflows/issues/84)) ([d2f26b2](https://github.com/LandinHaus/workflows/commit/d2f26b2f512159c87c7199425122a6a4db6992c2))

## [0.11.2](https://github.com/LandinHaus/workflows/compare/v0.11.1...v0.11.2) (2026-12-17)


### Bug fixes

* **templates:** sync the community templates with the CedarLoom rules ([#79](https://github.com/LandinHaus/workflows/issues/79)) ([6a69a3a](https://github.com/LandinHaus/workflows/commit/6a69a3a871eb1cf64f1bc896a703ef309486a915))

## [0.11.1](https://github.com/LandinHaus/workflows/compare/v0.11.0...v0.11.1) (2026-12-16)


### Bug fixes

* **gates:** remove Docker Hub pulls from actionlint and devcontainer ([#77](https://github.com/LandinHaus/workflows/issues/77)) ([ca15112](https://github.com/LandinHaus/workflows/commit/ca151121ab8c030d13c52bc1113e0fb4147cd27d))

## [0.11.0](https://github.com/LandinHaus/workflows/compare/v0.10.1...v0.11.0) (2026-12-16)


### Features

* **templates:** the pull request template opens with a short summary ([#73](https://github.com/LandinHaus/workflows/issues/73)) ([2a7cab5](https://github.com/LandinHaus/workflows/commit/2a7cab528d27339088297ec3fd30f1b520c4e016))

## [0.10.1](https://github.com/LandinHaus/workflows/compare/v0.10.0...v0.10.1) (2026-12-15)


### Bug fixes

* **release:** finish-release links a BREAKING CHANGE footer's note to its pull request ([#69](https://github.com/LandinHaus/workflows/issues/69)) ([5366d51](https://github.com/LandinHaus/workflows/commit/5366d512d0cb9d350551ca627db8cc2bea3d0171))

## [0.10.0](https://github.com/LandinHaus/workflows/compare/v0.9.0...v0.10.0) (2026-12-15)


### Features

* **release:** finish-release names a release &lt;repository&gt; v&lt;version&gt; with one flat list of notes ([#61](https://github.com/LandinHaus/workflows/issues/61)) ([7e6ef98](https://github.com/LandinHaus/workflows/commit/7e6ef982e98b602fea68b932cca4e679f25d85b4))
* **release:** the release templates call release-please.yml, which reads the App client ID in its environment ([#64](https://github.com/LandinHaus/workflows/issues/64)) ([7ba1513](https://github.com/LandinHaus/workflows/commit/7ba151364e281de4ff90b283cf13fc69d0f24570))


### Bug fixes

* apply the small fixes of the maintain audit: npm build pipefail, pins, tests-guard cases, docs ([#63](https://github.com/LandinHaus/workflows/issues/63)) ([359fcd8](https://github.com/LandinHaus/workflows/commit/359fcd8020e3515b8847ce53030bcda82a8f5238))

## [0.9.0](https://github.com/LandinHaus/workflows/compare/v0.8.1...v0.9.0) (2026-12-14)


### Features

* **gates:** reject tracked em dashes and emojis and detect test file renames in tests-guard ([#59](https://github.com/LandinHaus/workflows/issues/59)) ([4b3d464](https://github.com/LandinHaus/workflows/commit/4b3d46460b94a0e16447e719a5d80255c4a8eda3))

## [0.8.1](https://github.com/LandinHaus/workflows/compare/v0.8.0...v0.8.1) (2026-12-14)


### Bug Fixes

* **pages:** the deploy job skips a build that main or a newer release has passed ([#54](https://github.com/LandinHaus/workflows/issues/54)) ([fc0b434](https://github.com/LandinHaus/workflows/commit/fc0b434fb7d20bfdb1996690412e1fd103781455))

## [0.8.0](https://github.com/LandinHaus/workflows/compare/v0.7.1...v0.8.0) (2026-12-12)


### Features

* **gates:** an optional tests-guard job for deleted tests and added .only or .skip ([#51](https://github.com/LandinHaus/workflows/issues/51)) ([b44a52d](https://github.com/LandinHaus/workflows/commit/b44a52d714546c105cd29dbd5308df53107db298))
* **templates:** the issue forms and work item ask for done items with a check ([#49](https://github.com/LandinHaus/workflows/issues/49)) ([a74dda4](https://github.com/LandinHaus/workflows/commit/a74dda4695d4a6a6be8ff1faae9fbc446f48ff33))
* **templates:** the shared pull request template has a Done when section ([#52](https://github.com/LandinHaus/workflows/issues/52)) ([58b9f36](https://github.com/LandinHaus/workflows/commit/58b9f36fe4bce42afdf182eae1b66a4f9af91a83))

## [0.7.1](https://github.com/LandinHaus/workflows/compare/v0.7.0...v0.7.1) (2026-12-11)


### Bug Fixes

* a failed site server start prints its output ([#43](https://github.com/LandinHaus/workflows/issues/43)) ([bedc90e](https://github.com/LandinHaus/workflows/commit/bedc90eea9cf6d1dda462972be2feb48f349d009))

## [0.7.0](https://github.com/LandinHaus/workflows/compare/v0.6.0...v0.7.0) (2026-12-10)


### Features

* add community templates, their sync script and a pr-body gates input ([#37](https://github.com/LandinHaus/workflows/issues/37)) ([f8e8db1](https://github.com/LandinHaus/workflows/commit/f8e8db1ea16b721ce609c632c32c48623b369747))

## [0.6.0](https://github.com/LandinHaus/workflows/compare/v0.5.0...v0.6.0) (2026-12-10)


### Features

* add caller inputs to gates, release-please and pages ([#34](https://github.com/LandinHaus/workflows/issues/34)) ([1663a2a](https://github.com/LandinHaus/workflows/commit/1663a2adc27c0ed6c4fdbccc62fa2a07ed34641e))
* add optional a11y, perf and links gates to gates.yml ([#39](https://github.com/LandinHaus/workflows/issues/39)) ([b421b5b](https://github.com/LandinHaus/workflows/commit/b421b5b5802a201e57d30282a742011360a34f4a))

## [0.5.0](https://github.com/LandinHaus/workflows/compare/v0.4.0...v0.5.0) (2026-12-09)


### Features

* add a reusable Pages workflow with the newest release at the root and main under /next/ ([#27](https://github.com/LandinHaus/workflows/issues/27)) ([b8b6314](https://github.com/LandinHaus/workflows/commit/b8b6314cb9cd6e943d4ab6591229f6872a3d0a9d))
* add a reusable release-please workflow, a CodeQL queries input and a title-only gates input ([#31](https://github.com/LandinHaus/workflows/issues/31)) ([686927b](https://github.com/LandinHaus/workflows/commit/686927b08b4869e2734e68444cda10895c226875))

## [0.4.0](https://github.com/LandinHaus/workflows/compare/v0.3.0...v0.4.0) (2026-12-09)


### ⚠ BREAKING CHANGES

* remove the weekly release and ready auto-merge workflows ([#22](https://github.com/LandinHaus/workflows/issues/22))

### Features

* add a CODEOWNERS template ([#25](https://github.com/LandinHaus/workflows/issues/25)) ([4bd0b9d](https://github.com/LandinHaus/workflows/commit/4bd0b9d99b54c82239a8e07dcd27dca3e05e600d))


### Bug Fixes

* cedarloom.json in the current format ([#19](https://github.com/LandinHaus/workflows/issues/19)) ([58123d5](https://github.com/LandinHaus/workflows/commit/58123d5c4d7d31710e718b6138f045eaa60e5ff3))


### Miscellaneous Chores

* remove the weekly release and ready auto-merge workflows ([#22](https://github.com/LandinHaus/workflows/issues/22)) ([1c50283](https://github.com/LandinHaus/workflows/commit/1c50283c800896021da168e7d7f8a7e3a986cf15))

## [0.3.0](https://github.com/LandinHaus/workflows/compare/v0.2.0...v0.3.0) (2026-12-04)


### Features

* optional environment input for the npm publish workflow ([#13](https://github.com/LandinHaus/workflows/issues/13)) ([75043b2](https://github.com/LandinHaus/workflows/commit/75043b212630ed42af0f41d9a137f7a8b4641346))

## [0.2.0](https://github.com/LandinHaus/workflows/compare/v0.1.0...v0.2.0) (2026-12-02)


### Features

* reusable npm publish workflow ([#8](https://github.com/LandinHaus/workflows/issues/8)) ([28b98f3](https://github.com/LandinHaus/workflows/commit/28b98f313f9a7777529cb4c456ead4d38cd27859))
