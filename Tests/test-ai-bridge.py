import json, os, pathlib, struct, subprocess, sys, tempfile

binary = sys.argv[1]
extension_id = pathlib.Path('BrowserBridge/extension-id.txt').read_text().strip()
with tempfile.TemporaryDirectory(prefix='notch-ai-checks-') as temp:
    home = pathlib.Path(temp)
    env = dict(os.environ, NOTCH_AI_TEST_HOME=str(home))
    def call(args, data=b''):
        return subprocess.run([binary, *args], input=data, capture_output=True, env=env, check=True).stdout
    app = '/Applications/Notch.app'
    settings = home / '.claude/settings.json'
    settings.parent.mkdir()
    original = {'model': 'sonnet', 'hooks': {'PermissionRequest': [{'matcher': 'Bash', 'hooks': [{'type':'command','command':'existing-command'}]}]}}
    settings.write_text(json.dumps(original))
    call(['--install-hooks', app]); call(['--install-hooks', app])
    config = json.loads(settings.read_text())
    assert config['model'] == 'sonnet'
    groups = config['hooks']['PermissionRequest']
    assert len(groups) == 2 and groups[0]['hooks'][0]['command'] == 'existing-command'
    assert json.loads(settings.with_suffix('.json.notch-ai-backup').read_text()) == original
    assert (home / '.codex/hooks.json').exists() and (home / '.gemini/settings.json').exists()
    inbox = home / 'Library/Application Support/NotchUnified/AI/inbox'
    def hook(provider, event, data):
        return call(['--hook', provider, event], json.dumps({'session_id': 'session-1', **data}).encode())
    assert hook('codex', 'PermissionRequest', {'tool_name':'Bash', 'tool_input': {'command':'SECRET-COMMAND'}}) == b''
    events = list(inbox.glob('*.json')); assert len(events) == 1
    data = json.loads(events[0].read_text()); assert data['state'] == 'attention' and data['request'] == 'Bash'
    assert 'SECRET' not in events[0].read_text()
    assert events[0].stat().st_mode & 0o777 == 0o600
    before = len(events)
    hook('claude', 'Notification', {'notification_type':'idle_prompt'})
    assert len(list(inbox.glob('*.json'))) == before
    hook('gemini', 'Notification', {'notification_type':'ToolPermission'})
    assert len(list(inbox.glob('*.json'))) == before + 1
    body = json.dumps({'provider':'claude','session':'tab-1','state':'attention','url':'https://claude.ai/chat/123?secret=1'}).encode()
    frame = struct.pack('<I', len(body)) + body
    response = call([f'chrome-extension://{extension_id}/'], frame)
    length = struct.unpack('<I', response[:4])[0]
    assert json.loads(response[4:4+length]) == {'ok':True}
    native = [json.loads(p.read_text()) for p in inbox.glob('*.json') if json.loads(p.read_text())['source'] == 'browser']
    assert len(native) == 1 and native[0]['url'] == 'https://claude.ai/chat/123'
    call(['chrome-extension://untrusted/'], frame)
    assert len(list(inbox.glob('*.json'))) == before + 2
    hook('codex', 'PostToolUse', {'tool_name':'Bash'})
    settings.write_text('{invalid')
    result = subprocess.run([binary, '--install-hooks', app], capture_output=True, env=env)
    assert result.returncode == 1 and settings.read_text() == '{invalid'
    print('AI bridge: preserved settings, idempotent install, no approval output, privacy, permissions, browser framing/origin, malformed config passed')
