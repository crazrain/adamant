# q4chat-probe.ps1 - chat requests with NO system prompt: one English, one Korean.
# Separates the model from the client's system prompt, and from any script encoding mangling.
# Run while qwen4.bat serves. No serving is started here.
$ErrorActionPreference = 'Stop'
function Ask([string]$label, [string]$text) {
    $body = @{
        model = 'Qwen4-35B-A3B'
        messages = @(@{ role = 'user'; content = $text })
        max_tokens = 128
        temperature = 0.3
    } | ConvertTo-Json -Depth 5 -Compress
    $r = Invoke-RestMethod -Uri 'http://127.0.0.1:8080/v1/chat/completions' -Method Post `
        -ContentType 'application/json; charset=utf-8' -Body ([Text.Encoding]::UTF8.GetBytes($body)) -TimeoutSec 300
    $m = $r.choices[0].message
    "== $label"
    "   sent:    " + ($text -replace '\s+', ' ')
    "   finish:  " + $r.choices[0].finish_reason
    "   content: " + ($m.content -replace '\s+', ' ')
    if ($m.reasoning_content) {
        "   reason:  " + ($m.reasoning_content.Substring(0, [Math]::Min(200, $m.reasoning_content.Length)) -replace '\s+', ' ')
    }
    "   usage:   prompt=$($r.usage.prompt_tokens) completion=$($r.usage.completion_tokens)"
}
Ask 'en' 'Reply in exactly two English sentences: what is 12 times 12?'
Ask 'ko' '안녕. 두 문장으로 답해줘.'
