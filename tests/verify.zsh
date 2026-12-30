#!/bin/zsh -f
# Each subprocess is part of this one locked, sequential verification.
emulate -LR zsh
setopt errexit nounset pipefail
cd "${0:A:h:h}"
if (( $+commands[agent-test-lock] )) && [[ ${1:-} != --under-lock ]]; then
  exec agent-test-lock --lane farol-verification -- /bin/zsh -f "${0:A}" --under-lock
fi

/bin/zsh -f tests/plan.zsh
/bin/zsh -f deployment/test.zsh
python3 -B -m unittest discover -s client -p 'test_*.py' -v
export FAROL_BUILD_DIR=${FAROL_BUILD_DIR:-$PWD/.build}
[[ $FAROL_BUILD_DIR == /* ]] || { print -u2 'Use an absolute build directory.'; exit 64; }
swift build --scratch-path "$FAROL_BUILD_DIR" -c release -j 4
./deployment/farol-install.zsh preview "$FAROL_BUILD_DIR/release/farold"
swift test --scratch-path "$FAROL_BUILD_DIR" -j 4
python3 -B tests/rehearsal.py
./farol demo
