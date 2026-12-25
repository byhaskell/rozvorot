#!/bin/zsh
# Поведінку задає слово в тексті сторінки: SLOW, WAIT, FAIL, LONG. WAIT чекає, доки тест створить $FAKE_LOG.go
print -r -- "retries=$CLAUDE_CODE_MAX_RETRIES ${*//$'\n'/ }" >> $FAKE_LOG
cat > $FAKE_LOG.input
page=$(grep -oE '<page>[^<]*' $FAKE_LOG.input)
[[ $page == *SLOW* ]] && exec sleep 30
if [[ $page == *WAIT* ]]; then
  for i in {1..600}; do [[ -e $FAKE_LOG.go ]] && break; sleep 0.05; done
fi
print 'попередження не в JSON'
print '{"type":"system","subtype":"init"}'
if [[ $page == *FAIL* ]]; then
  print '{"type":"result","is_error":true,"result":"Usage limit reached"}'
  exit 1
fi
html='<p>Переклад</p>'
[[ $page == *LONG* ]] && html=$(printf '<p>Довгий переклад</p>%.0s' {1..200})
print -r -- '{"type":"result","is_error":false,"result":"'$html'"}'
