## 1. Install 11 as GA (Red-Green-Green)

- [x] 1.1 Red: add a check to `test/dockerfile.test.sh` that no `dotnet-install` call uses `--quality preview`, and that channel 11.0 is installed. See it fail.
- [x] 1.2 Green: drop `--quality preview` in the Dockerfile; update comments and `README.md`. Run every `test/*.test.sh`.

## 2. Real image

- [x] 2.1 After a rebuild, `dotnet --list-sdks` shows 11.0.1xx with no `rc` or `preview` suffix.
