# Concerto Test Suite

Self-contained integration and unit tests for Concerto.

## Running

Run all test suites:

```sh
./tests/run_tests.sh
```

Run a single test suite:

```sh
./tests/test_core.sh
./tests/test_prebuilt.sh
./tests/test_doxygen.sh
./tests/test_variables.sh
./tests/test_standards_and_flags.sh
./tests/test_jni.sh
./tests/test_memcheck.sh
./tests/test_coverage.sh
./tests/test_negative_compile.sh
./tests/test_install.sh
./tests/test_standard_targets.sh
./tests/test_verilator.sh
```

## Notes

- Each test script generates its fixture project in a temporary directory via `mktemp -d` and cleans it up on exit, so no literal `concerto.mak` files live under `tests/` (avoiding accidental discovery when Concerto is embedded inside another repository).
- Live `doxygen` tests in `test_doxygen.sh` automatically run when `doxygen` is available in `PATH` and are skipped otherwise (the `tools/doxyfile.awk` rewriting tests always run).
