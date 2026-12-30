"""Install at /farol-tests.py in the qualified guest image only."""

import sys
import unittest


class Results(unittest.TestResult):
    def __init__(self):
        super().__init__()
        self.passed = []

    def addSuccess(self, test):
        super().addSuccess(test)
        self.passed.append(test.id())


def main():
    suite = unittest.defaultTestLoader.discover("/input")
    result = Results()
    suite.run(result)
    if (not result.wasSuccessful() or not result.passed or result.skipped
            or result.expectedFailures or result.testsRun != len(result.passed)
            or len(result.passed) != len(set(result.passed))):
        return 1
    for name in sorted(result.passed):
        print("PASS " + name)
    return 0


if __name__ == "__main__":
    sys.exit(main())
