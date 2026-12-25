#!/bin/zsh
# Поведінку задає слово в тексті сторінки: SLOW, WAIT, FAIL, LONG
print -r -- "retries=$CLAUDE_CODE_MAX_RETRIES ${*//$'\n'/ }" >> $FAKE_LOG
cat > $FAKE_LOG.input
page=$(grep -oE '<page>[^<]*' $FAKE_LOG.input)
[[ $page == *SLOW* ]] && exec sleep 30
[[ $page == *WAIT* ]] && sleep 1
print 'попередження не в JSON'
print '{"type":"system","subtype":"init"}'
if [[ $page == *FAIL* ]]; then
  print '{"type":"result","is_error":true,"result":"Usage limit reached"}'
  exit 1
fi
html='<p>Переклад</p>'
[[ $page == *LONG* ]] && html=$(printf '<p>Довгий переклад</p>%.0s' {1..200})
print -r -- '{"type":"result","is_error":false,"result":"'$html'"}'
