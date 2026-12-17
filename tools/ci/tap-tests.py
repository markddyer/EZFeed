#!/usr/bin/env python3
"""Runs one part of the tap tests on GitHub, with one second try (DX20).

GitHub's machine sometimes stops for 1 to 3 minutes in the middle of a tap test. Xcode's own second try
(`-retry-tests-on-failure`) does not run a test again after it went over its time (checked 16 December 2026), so this
tool does it. First it lists the tests of its part. It runs them all. Then it runs each test with no pass one more
time. It ends well only when every listed test has passed.

A second try can also hide a real fault that shows only now and then, so each test that needed one gets a warning on
the run's page. A test that needs one again and again has a fault: fix it. When more than MOST tests have no pass,
something is broken for real, and there is no second try.

Settings (environment, from `.github/workflows/ci.yml`): SIM (the simulator), PART (1 or 2), PART_1_TAPS (the suites
of part 1; part 2 is every other suite), LIMITS and SIGNING (more xcodebuild words).
"""

import json
import os
import re
import shlex
import subprocess
import sys
import tempfile

TARGET = "EZFeedUITests"
MOST = 4
PASSED = re.compile(r"Test Case '-\[" + TARGET + r"\.(\w+) (\w+)\]' passed")


def command(choice):
    return [
        "xcodebuild", "test-without-building", "-project", "EZFeed.xcodeproj", "-scheme", "EZFeedDev",
        "-destination", f"platform=iOS Simulator,id={os.environ['SIM']}", "-derivedDataPath", "build",
        *shlex.split(os.environ.get("LIMITS", "")), *choice, *shlex.split(os.environ.get("SIGNING", "")),
    ]


def listed(choice):
    """Every test of this part, as Xcode lists them: "FoodUITests/test_name"."""
    with tempfile.TemporaryDirectory() as folder:
        path = os.path.join(folder, "tests.json")
        subprocess.run(
            command(choice) + ["-enumerate-tests", "-test-enumeration-style", "flat", "-test-enumeration-format",
                               "json", "-test-enumeration-output-path", path],
            check=True, stdout=subprocess.DEVNULL)
        with open(path) as file:
            answer = json.load(file)
    names = [test["identifier"] for value in answer["values"] for test in value["enabledTests"]]
    return [name.removeprefix(TARGET + "/").removesuffix("()") for name in names if name.startswith(TARGET + "/")]


def run(choice):
    """Runs the tests, shows the log as it comes, and gives the tests that passed."""
    passed = set()
    with subprocess.Popen(command(choice), stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True,
                          errors="replace") as tests:
        for line in tests.stdout:
            print(line, end="", flush=True)
            found = PASSED.search(line)
            if found:
                passed.add(f"{found[1]}/{found[2]}")
    return passed


def main():
    part_1 = os.environ["PART_1_TAPS"].split()
    if os.environ["PART"] == "1":
        choice = [f"-only-testing:{TARGET}/{suite}" for suite in part_1]
    else:
        choice = [f"-only-testing:{TARGET}"] + [f"-skip-testing:{TARGET}/{suite}" for suite in part_1]
    tests = listed(choice)
    if not tests:
        sys.exit("TAP_TESTS_NONE: Xcode lists no tap test for this part. fix: look at PART_1_TAPS in ci.yml")
    print(f"tap tests in part {os.environ['PART']}: {len(tests)}", flush=True)

    passed = run(choice)
    again = [test for test in tests if test not in passed]
    if again and len(again) <= MOST:
        print(f"\nsecond try: {', '.join(again)}\n", flush=True)
        second = run([f"-only-testing:{TARGET}/{test}" for test in again])
        for test in again:
            if test in second:
                print(f"::warning title=Second try::{test} failed, then passed on its second try.")
        again = [test for test in again if test not in second]
    for test in again:
        print(f"::error title=Tap test::{test} did not pass.")
    print(f"tap tests passed: {len(tests) - len(again)} of {len(tests)}")
    sys.exit(1 if again else 0)


if __name__ == "__main__":
    main()
