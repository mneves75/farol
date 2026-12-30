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
python3 -B client/test_farol.py -v
swift build -c release -j 4
./deployment/farol-install.zsh preview "$PWD/.build/release/farold"
swift test -j 4
python3 -B tests/rehearsal.py
./farol demo
