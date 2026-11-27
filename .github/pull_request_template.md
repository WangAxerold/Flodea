<!--
[INPUT]: CONTRIBUTING.md 的提交与 PR 约定
[OUTPUT]: 开 PR 时预填的清单
[POS]: .github/ 下的 PR 模板
[PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
-->

## What this changes

<!-- What a user would notice, and why. Link the issue if there is one: "Fixes #123". -->

## How I checked it

<!-- Tests you added or changed. For anything visible, a preview screenshot (scripts/preview.sh), in both languages if the wording changed. -->

## Checklist

- [ ] `swift build` and `swift test` pass
- [ ] New or changed behavior has a unit test (a bug fix has a test that fails without it)
- [ ] Every new interface string is written as `t("中文", "English")`
- [ ] No file grows past 800 lines
- [ ] `version.yaml` and `CHANGELOG.md` are unchanged (the maintainer updates them when releasing)
