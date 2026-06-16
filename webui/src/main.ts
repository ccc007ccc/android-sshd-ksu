import { enableEdgeToEdge, exec, toast } from 'kernelsu';
import './style.css';

type Tab = 'dashboard' | 'security' | 'diagnostics' | 'settings';

type StatusData = {
  ok?: boolean;
  running?: boolean;
  pid?: string;
  port?: number;
  listen?: string;
  account?: string;
  home?: string;
  workdir?: string;
  shell?: string;
  autostart?: boolean;
  provider?: string;
  client?: string;
  localIp?: string;
  cgroup?: string;
  session?: string;
  supervisorRunning?: boolean;
  supervisorPid?: string;
  passwordConfigured?: boolean;
  authorizedKeysConfigured?: boolean;
  dataRoot?: string;
  logPath?: string;
  error?: string;
  commands?: {
    ssh?: string;
    sshd?: string;
    androidSshd?: string;
  };
};

type ApiResponse = Record<string, unknown> & {
  ok?: boolean;
  error?: string;
  output?: string;
};

type ExecResult = {
  errno: number;
  stdout: string;
  stderr: string;
};

type ExecOptions = {
  env?: Record<string, string>;
};

type WebuiConfig = {
  api?: unknown;
  moduleId?: unknown;
  moduleTarget?: unknown;
};

type SheetState =
  | { kind: 'none' }
  | { kind: 'port' }
  | { kind: 'listen' }
  | { kind: 'password' }
  | { kind: 'output'; title: string };

type NavItem = {
  tab: Tab;
  label: string;
};

const DEFAULT_API = '/data/adb/modules/android-sshd/android-sshd/bin/android-sshd-webui-api.sh';
const app = document.querySelector<HTMLDivElement>('#app')!;

const state = {
  apiPath: DEFAULT_API,
  moduleId: 'android-sshd',
  moduleTarget: 'sshd',
  activeTab: 'dashboard' as Tab,
  status: null as StatusData | null,
  output: '',
  busy: '',
  sheet: { kind: 'none' } as SheetState,
  forms: {
    port: '8022',
    listen: '0.0.0.0',
    password: '',
    passwordConfirm: '',
  },
};

try {
  enableEdgeToEdge(true);
} catch {}

const navItems: NavItem[] = [
  { tab: 'dashboard', label: '概览' },
  { tab: 'security', label: '安全' },
  { tab: 'diagnostics', label: '诊断' },
  { tab: 'settings', label: '设置' },
];

function escapeHtml(value: unknown): string {
  return String(value ?? '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}

function shellQuote(value: string): string {
  return `'${value.replace(/'/g, `'\\''`)}'`;
}

function notify(message: string): void {
  try {
    toast(message);
  } catch {}
}

function storageKey(name: string): string {
  return `android-sshd-webui:${name}`;
}

function readStorage(key: string): string | null {
  try {
    return localStorage.getItem(key);
  } catch {
    return null;
  }
}

function writeStorage(key: string, value: string): void {
  try {
    localStorage.setItem(key, value);
  } catch {}
}

function isValidTab(value: string): value is Tab {
  return navItems.some((item) => item.tab === value);
}

function restoreUi(): void {
  const tab = readStorage(storageKey('active-tab'));
  state.activeTab = tab && isValidTab(tab) ? tab : 'dashboard';
}

async function loadConfig(): Promise<void> {
  try {
    const response = await fetch('./android-sshd-webui-config.json', { cache: 'no-store' });
    if (!response.ok) return;
    const config = (await response.json()) as WebuiConfig;
    if (typeof config.api === 'string' && config.api.startsWith('/data/adb/modules/')) {
      state.apiPath = config.api;
    }
    if (typeof config.moduleId === 'string') state.moduleId = config.moduleId;
    if (typeof config.moduleTarget === 'string') state.moduleTarget = config.moduleTarget;
  } catch {}
}

async function callApi(action: string, args: string[] = []): Promise<ApiResponse> {
  const command = [state.apiPath, action, ...args].map(shellQuote).join(' ');
  const result = (await exec(command)) as ExecResult;
  return parseApiResult(result);
}

async function callApiWithEnv(action: string, args: string[], env: Record<string, string>): Promise<ApiResponse> {
  const command = [state.apiPath, action, ...args].map(shellQuote).join(' ');
  const execWithOptions = exec as unknown as (command: string, options?: ExecOptions) => Promise<ExecResult>;
  const result = await execWithOptions(command, { env });
  return parseApiResult(result);
}

function parseApiResult(result: ExecResult): ApiResponse {
  const text = result.stdout.trim() || result.stderr.trim();
  if (!text) return { ok: false, error: `命令没有输出，errno=${result.errno}` };
  try {
    const parsed = JSON.parse(text) as ApiResponse;
    if (result.errno !== 0 && parsed.ok !== false) {
      parsed.ok = false;
      parsed.error = `errno=${result.errno}`;
    }
    return parsed;
  } catch {
    return { ok: false, error: text };
  }
}

function responseText(response: ApiResponse): string {
  if (typeof response.output === 'string') return response.output;
  if (typeof response.error === 'string') return response.error;
  return JSON.stringify(response, null, 2);
}

function normalizeStatus(response: ApiResponse): StatusData {
  const status = response as StatusData;
  return {
    ...status,
    running: Boolean(status.running),
    port: typeof status.port === 'number' ? status.port : Number(status.port || 0),
    autostart: Boolean(status.autostart),
    supervisorRunning: Boolean(status.supervisorRunning),
    passwordConfigured: Boolean(status.passwordConfigured),
    authorizedKeysConfigured: Boolean(status.authorizedKeysConfigured),
  };
}

async function refresh(): Promise<void> {
  state.busy = 'refresh';
  render();
  try {
    const status = await callApi('status');
    state.status = normalizeStatus(status);
    if (state.status.port) state.forms.port = String(state.status.port);
    if (state.status.listen) state.forms.listen = state.status.listen;
    if (status.ok === false) state.output = responseText(status);
  } catch (error) {
    state.status = { ok: false, error: error instanceof Error ? error.message : String(error) };
    state.output = state.status.error || '';
    notify('刷新失败');
  } finally {
    state.busy = '';
    render();
  }
}

async function runAction(label: string, action: string, args: string[] = [], refreshAfter = true, showOutput = false): Promise<void> {
  state.busy = action;
  render();
  try {
    const response = await callApi(action, args);
    const failed = response.ok === false;
    state.output = responseText(response);
    notify(failed ? `${label}失败` : `${label}完成`);
    if (refreshAfter) await loadStatusAfterAction();
    if (failed || showOutput || !refreshAfter) state.sheet = { kind: 'output', title: failed ? `${label}失败` : label };
    else state.sheet = { kind: 'none' };
  } catch (error) {
    state.output = error instanceof Error ? error.message : String(error);
    state.sheet = { kind: 'output', title: `${label}失败` };
    notify(`${label}失败`);
  } finally {
    state.busy = '';
    render();
  }
}

async function loadStatusAfterAction(): Promise<void> {
  const status = await callApi('status');
  state.status = normalizeStatus(status);
  if (state.status.port) state.forms.port = String(state.status.port);
  if (state.status.listen) state.forms.listen = state.status.listen;
}

function validPort(value: string): boolean {
  if (!/^\d+$/.test(value)) return false;
  const port = Number(value);
  return Number.isInteger(port) && port >= 1 && port <= 65535;
}

function validListen(value: string): boolean {
  const parts = value.trim().split('.');
  return parts.length === 4 && parts.every((part) => /^\d{1,3}$/.test(part) && Number(part) >= 0 && Number(part) <= 255);
}

function validPassword(value: string): boolean {
  return value.length > 0 && !/[\x00-\x1F\x7F:\r\n]/.test(value);
}

function connectCommand(): string {
  const account = state.status?.account || 'root';
  const port = state.status?.port || 8022;
  const host = state.status?.localIp || '<device-ip>';
  return `ssh ${account}@${host} -p ${port}`;
}

function forwardCommand(): string {
  const port = state.status?.port || 8022;
  return `adb.exe forward tcp:2222 tcp:${port}`;
}

function statusClass(): string {
  if (!state.status) return 'unknown';
  if (state.status.ok === false) return 'bad';
  return state.status.running ? 'ok' : 'stop';
}

function statusLabel(): string {
  if (!state.status) return '读取中';
  if (state.status.ok === false) return '异常';
  return state.status.running ? '运行中' : '已停止';
}

function button(label: string, action: string, variant = '', disabled = false): string {
  return `<button class="${escapeHtml(variant)}" data-action="${escapeHtml(action)}" ${disabled ? 'disabled' : ''}>${escapeHtml(label)}</button>`;
}

function metric(label: string, value: unknown, tone = ''): string {
  return `<article class="metric-card ${escapeHtml(tone)}"><span>${escapeHtml(label)}</span><strong>${escapeHtml(value ?? '—')}</strong></article>`;
}

function detailGrid(items: Array<[string, unknown]>): string {
  return `<div class="detail-grid">${items
    .map(([label, value]) => `<div class="detail-item"><span>${escapeHtml(label)}</span><strong>${escapeHtml(value ?? '—')}</strong></div>`)
    .join('')}</div>`;
}

function badge(label: string, tone = ''): string {
  return `<span class="badge ${escapeHtml(tone)}">${escapeHtml(label)}</span>`;
}

function renderDashboard(): string {
  const status = state.status;
  const provider = status?.provider || 'none';
  const providerTone = provider === 'none' ? 'warning' : 'green';
  const passwordTone = status?.passwordConfigured ? 'green' : 'warning';
  const keysTone = status?.authorizedKeysConfigured ? 'green' : 'warning';
  return `
    <section class="metric-strip">
      ${metric('服务状态', statusLabel(), statusClass() === 'ok' ? 'success' : statusClass() === 'bad' ? 'danger' : 'warning')}
      ${metric('监听端口', status?.port || '—')}
      ${metric('账号', status?.account || 'root')}
      ${metric('自启', status?.autostart ? '已开启' : '已关闭', status?.autostart ? 'success' : '')}
    </section>
    <section class="panel command-panel">
      <div class="section-head">
        <div><p class="eyebrow">Service</p><h2>SSHD 快捷控制</h2></div>
        <span class="pill ${statusClass()}"><span></span>${statusLabel()}</span>
      </div>
      <div class="button-row">
        ${button('启动', 'start', '', Boolean(state.busy || status?.running))}
        ${button('停止', 'stop', 'danger', Boolean(state.busy || !status?.running))}
        ${button('重启', 'restart', 'ghost', Boolean(state.busy))}
        ${button('刷新', 'refresh', 'ghost', Boolean(state.busy))}
      </div>
    </section>
    <section class="panel">
      <div class="section-head">
        <div><p class="eyebrow">Readiness</p><h2>可用性检查</h2></div>
      </div>
      <div class="health-list">
        <div>${badge(provider === 'none' ? 'provider 缺失' : `provider ${provider}`, providerTone)}<small>打包时需要 Android arm64 SSH provider 资产。</small></div>
        <div>${badge(status?.client && status.client !== 'missing' ? 'ssh client 可用' : 'ssh client 缺失', status?.client && status.client !== 'missing' ? 'green' : 'warning')}<small>用于设备 shell 中的 ssh 命令。</small></div>
        <div>${badge(status?.passwordConfigured ? '密码已配置' : '密码未配置', passwordTone)}<small>SSH 密码认证状态。</small></div>
        <div>${badge(status?.authorizedKeysConfigured ? 'authorized_keys 已配置' : 'authorized_keys 未配置', keysTone)}<small>公钥文件独立检测，不会因密码已设置而显示已配置。</small></div>
      </div>
    </section>
    <section class="panel connect-panel">
      <div><p class="eyebrow">Connection</p><h2>连接提示</h2></div>
      <pre class="command-line">${escapeHtml(forwardCommand())}\nssh -p 2222 ${escapeHtml(status?.account || 'root')}@127.0.0.1\n${escapeHtml(connectCommand())}</pre>
      <p class="form-note">局域网 IP 由设备本地接口检测；真实公网 IP 受 NAT/运营商网络影响，请通过路由器或外部查询手动确认。</p>
      <div class="button-row compact">${button('复制 adb forward', 'copy-forward', 'ghost', false)}${button('复制 SSH 命令', 'copy-connect', 'ghost', false)}</div>
    </section>
  `;
}

function renderSecurity(): string {
  const status = state.status;
  return `
    <section class="panel settings-panel">
      <div class="section-head">
        <div><p class="eyebrow">Security</p><h2>账号与认证</h2></div>
        ${badge(status?.passwordConfigured ? '密码已设置' : '密码未设置', status?.passwordConfigured ? 'green' : 'warning')}
      </div>
      <div class="setting-row">
        <div><strong>登录账号</strong><small>首版固定为模块账号；登录 shell 由模块配置选择。</small></div>
        <span class="mono">${escapeHtml(status?.account || 'root')}</span>
      </div>
      <div class="setting-row">
        <div><strong>修改 SSH 密码</strong><small>密码通过 KernelSU env 传给后端，不进入命令行参数。</small></div>
        <button data-sheet="password" ${state.busy ? 'disabled' : ''}>修改密码</button>
      </div>
      <div class="setting-row">
        <div><strong>Authorized keys</strong><small>${escapeHtml(status?.home || '/data/local/android-sshd/home/root')}/.ssh/authorized_keys</small></div>
        ${badge(status?.authorizedKeysConfigured ? '已配置' : '未配置', status?.authorizedKeysConfigured ? 'green' : '')}
      </div>
    </section>
  `;
}

function renderDiagnostics(): string {
  const status = state.status;
  return `
    <section class="panel command-panel">
      <div class="section-head"><div><p class="eyebrow">Diagnostics</p><h2>诊断与日志</h2></div></div>
      <div class="button-row">
        ${button('运行 doctor', 'doctor', '', Boolean(state.busy))}
        ${button('查看日志', 'logs', 'ghost', Boolean(state.busy))}
        ${button('刷新状态', 'refresh', 'ghost', Boolean(state.busy))}
      </div>
    </section>
    <section class="panel">
      ${detailGrid([
        ['API', state.apiPath],
        ['Module id', state.moduleId],
        ['Provider', status?.provider || 'none'],
        ['Client', status?.client || 'missing'],
        ['PID', status?.pid || '—'],
        ['Supervisor', status?.supervisorRunning ? `运行中 ${status.supervisorPid || ''}` : '未运行'],
        ['Session', status?.session || '—'],
        ['Cgroup', status?.cgroup || '—'],
        ['Home', status?.home || '—'],
        ['Workdir', status?.workdir || '—'],
        ['Shell', status?.shell || '—'],
        ['Data root', status?.dataRoot || '—'],
        ['Log', status?.logPath || '—'],
        ['ssh wrapper', status?.commands?.ssh || '/data/adb/ksu/bin/ssh'],
        ['sshd wrapper', status?.commands?.sshd || '/data/adb/ksu/bin/sshd'],
      ])}
    </section>
    ${renderOutputAccordion()}
  `;
}

function renderSettings(): string {
  const status = state.status;
  const autostart = Boolean(status?.autostart);
  return `
    <section class="panel settings-panel">
      <div class="section-head"><div><p class="eyebrow">Settings</p><h2>监听与开机行为</h2></div></div>
      <div class="setting-row">
        <div><strong>监听端口</strong><small>${Number(status?.port || 0) < 1024 ? '当前是特权端口，只建议可信网络使用。' : '默认 8022，适合 adb forward 和局域网连接。'}</small></div>
        <button data-sheet="port" ${state.busy ? 'disabled' : ''}>${escapeHtml(status?.port || 8022)}</button>
      </div>
      <div class="setting-row">
        <div><strong>开机自启</strong><small>只有认证配置完成后才允许开启，避免安装后暴露 SSH。</small></div>
        <button class="switch ${autostart ? 'on' : ''}" data-action="toggle-autostart" ${state.busy ? 'disabled' : ''}><span></span>${autostart ? '已开启' : '已关闭'}</button>
      </div>
      <div class="setting-row">
        <div><strong>监听地址</strong><small>0.0.0.0 表示所有接口；127.0.0.1 仅适合 adb forward。</small></div>
        <button data-sheet="listen" ${state.busy ? 'disabled' : ''}>${escapeHtml(status?.listen || '0.0.0.0')}</button>
      </div>
    </section>
  `;
}

function renderOutputAccordion(): string {
  if (!state.output) return '';
  return `<section class="panel output-panel"><div class="section-head"><div><p class="eyebrow">Output</p><h2>最近输出</h2></div><button class="ghost small" data-action="output">打开</button></div><pre class="output-pre compact-pre">${escapeHtml(state.output)}</pre></section>`;
}

function renderMain(): string {
  if (state.activeTab === 'security') return renderSecurity();
  if (state.activeTab === 'diagnostics') return renderDiagnostics();
  if (state.activeTab === 'settings') return renderSettings();
  return renderDashboard();
}

function renderNav(className: string): string {
  return `<nav class="${escapeHtml(className)}" aria-label="主导航">${navItems
    .map(
      (item) => `<button class="nav-item ${state.activeTab === item.tab ? 'active' : ''}" data-tab="${item.tab}" ${state.activeTab === item.tab ? 'aria-current="page"' : ''}>${escapeHtml(item.label)}</button>`,
    )
    .join('')}</nav>`;
}

function renderBrand(): string {
  return `<div class="brand"><span class="logo">SS</span><div><strong>Android SSHD</strong><small>KernelSU WebUI</small></div></div>`;
}

function renderTopActions(): string {
  const output = state.output ? button('输出', 'output', 'ghost', false) : '';
  return `<span class="pill ${statusClass()}"><span></span>${statusLabel()}</span>${button(state.busy === 'refresh' ? '刷新中…' : '刷新', 'refresh', 'ghost', Boolean(state.busy))}${output}`;
}

function pageIntro(): string {
  return `
    <section class="page-intro">
      <div><p class="eyebrow">Android host SSH</p><h1>SSHD 管理面板</h1></div>
      <p>管理 Android 主机 SSH 服务、端口、密码和 shell 环境。</p>
      <div class="top-actions">${renderTopActions()}</div>
    </section>
  `;
}

function renderSheet(): string {
  if (state.sheet.kind === 'none') return '';
  const close = '<button class="icon-button" data-action="close-sheet" aria-label="关闭">关闭</button>';
  if (state.sheet.kind === 'port') {
    const warning = validPort(state.forms.port) && Number(state.forms.port) < 1024 ? '<p class="form-note warning-note">特权端口会对网络暴露更敏感，只建议在可信网络或 adb forward 场景使用。</p>' : '';
    return `<div class="sheet-backdrop" data-backdrop="sheet"><section class="sheet" role="dialog" aria-modal="true" aria-labelledby="port-title" data-stop-close><header><div><p class="eyebrow">Port</p><h2 id="port-title">修改监听端口</h2></div>${close}</header><label>端口<input id="port-input" inputmode="numeric" value="${escapeHtml(state.forms.port)}" /></label>${warning}<footer class="sheet-footer"><button class="ghost" data-action="close-sheet">取消</button>${button('保存端口', 'submit-port', '', Boolean(state.busy))}</footer></section></div>`;
  }
  if (state.sheet.kind === 'listen') {
    const warning = state.forms.listen === '0.0.0.0' ? '<p class="form-note warning-note">0.0.0.0 会监听所有网络接口，请只在可信网络或已配置强认证时使用。</p>' : '<p class="form-note">示例：127.0.0.1 仅本机/adb forward，0.0.0.0 所有接口。</p>';
    return `<div class="sheet-backdrop" data-backdrop="sheet"><section class="sheet" role="dialog" aria-modal="true" aria-labelledby="listen-title" data-stop-close><header><div><p class="eyebrow">Listen</p><h2 id="listen-title">修改监听地址</h2></div>${close}</header><label>监听地址<input id="listen-input" inputmode="decimal" value="${escapeHtml(state.forms.listen)}" /></label>${warning}<footer class="sheet-footer"><button class="ghost" data-action="close-sheet">取消</button>${button('保存监听地址', 'submit-listen', '', Boolean(state.busy))}</footer></section></div>`;
  }
  if (state.sheet.kind === 'password') {
    return `<div class="sheet-backdrop" data-backdrop="sheet"><section class="sheet" role="dialog" aria-modal="true" aria-labelledby="password-title" data-stop-close><header><div><p class="eyebrow">Password</p><h2 id="password-title">修改 SSH 密码</h2></div>${close}</header><label>新密码<input id="password-input" type="password" autocomplete="new-password" value="${escapeHtml(state.forms.password)}" /></label><label>确认密码<input id="password-confirm-input" type="password" autocomplete="new-password" value="${escapeHtml(state.forms.passwordConfirm)}" /></label><p class="form-note">密码只通过 KernelSU env 传给后端，执行后会清空表单。</p><footer class="sheet-footer"><button class="ghost" data-action="close-sheet">取消</button>${button('保存密码', 'submit-password', '', Boolean(state.busy))}</footer></section></div>`;
  }
  return `<div class="sheet-backdrop" data-backdrop="sheet"><section class="sheet tall" role="dialog" aria-modal="true" aria-labelledby="output-title" data-stop-close><header><div><p class="eyebrow">Output</p><h2 id="output-title">${escapeHtml(state.sheet.title)}</h2></div>${close}</header><pre class="output-pre">${escapeHtml(state.output || '暂无输出')}</pre></section></div>`;
}

function render(): void {
  app.innerHTML = `
    <main class="app-shell">
      <aside class="side-rail">${renderBrand()}${renderNav('side-nav')}</aside>
      <section class="workspace">
        <header class="mobile-header">${renderBrand()}<span class="pill ${statusClass()}"><span></span>${statusLabel()}</span></header>
        ${pageIntro()}
        <div class="page-stack">${renderMain()}</div>
      </section>
      ${renderNav('bottom-nav')}
      ${renderSheet()}
    </main>
  `;
}

function syncInput(target: HTMLInputElement): void {
  if (target.id === 'port-input') state.forms.port = target.value.trim();
  if (target.id === 'listen-input') state.forms.listen = target.value.trim();
  if (target.id === 'password-input') state.forms.password = target.value;
  if (target.id === 'password-confirm-input') state.forms.passwordConfirm = target.value;
}

async function copyText(text: string, label: string): Promise<void> {
  try {
    await navigator.clipboard.writeText(text);
    notify(`${label}已复制`);
  } catch {
    state.output = text;
    state.sheet = { kind: 'output', title: label };
    render();
  }
}

async function submitPort(): Promise<void> {
  if (!validPort(state.forms.port)) {
    notify('端口必须是 1-65535');
    return;
  }
  await runAction('修改端口', 'set-port', [state.forms.port]);
}

async function submitListen(): Promise<void> {
  if (!validListen(state.forms.listen)) {
    notify('监听地址必须是有效 IPv4，例如 0.0.0.0');
    return;
  }
  await runAction('修改监听地址', 'set-listen', [state.forms.listen]);
}

async function submitPassword(): Promise<void> {
  if (!validPassword(state.forms.password)) {
    notify('密码不能为空，且不能包含控制字符或冒号');
    return;
  }
  if (state.forms.password !== state.forms.passwordConfirm) {
    notify('两次密码不一致');
    return;
  }
  state.busy = 'set-password';
  render();
  try {
    const response = await callApiWithEnv('set-password', [], { ANDROID_SSHD_PASSWORD: state.forms.password });
    const failed = response.ok === false;
    state.output = responseText(response);
    state.forms.password = '';
    state.forms.passwordConfirm = '';
    notify(failed ? '修改密码失败' : '密码已更新');
    await loadStatusAfterAction();
    state.sheet = failed ? { kind: 'output', title: '修改密码失败' } : { kind: 'none' };
  } catch (error) {
    state.output = error instanceof Error ? error.message : String(error);
    state.sheet = { kind: 'output', title: '修改密码失败' };
    notify('修改密码失败');
  } finally {
    state.busy = '';
    render();
  }
}

app.addEventListener('input', (event) => {
  const target = event.target;
  if (target instanceof HTMLInputElement) syncInput(target);
});

app.addEventListener('click', async (event) => {
  const target = event.target as HTMLElement;

  if (target.dataset.backdrop === 'sheet') {
    state.sheet = { kind: 'none' };
    render();
    return;
  }

  const tab = target.closest<HTMLElement>('[data-tab]');
  if (tab?.dataset.tab && isValidTab(tab.dataset.tab)) {
    state.activeTab = tab.dataset.tab;
    writeStorage(storageKey('active-tab'), state.activeTab);
    render();
    return;
  }

  const sheet = target.closest<HTMLElement>('[data-sheet]');
  if (sheet?.dataset.sheet === 'port') {
    state.forms.port = String(state.status?.port || 8022);
    state.sheet = { kind: 'port' };
    render();
    return;
  }
  if (sheet?.dataset.sheet === 'listen') {
    state.forms.listen = state.status?.listen || '0.0.0.0';
    state.sheet = { kind: 'listen' };
    render();
    return;
  }
  if (sheet?.dataset.sheet === 'password') {
    state.forms.password = '';
    state.forms.passwordConfirm = '';
    state.sheet = { kind: 'password' };
    render();
    return;
  }

  const action = target.closest<HTMLElement>('[data-action]')?.dataset.action;
  if (!action) return;

  if (action === 'close-sheet') {
    state.sheet = { kind: 'none' };
    render();
    return;
  }
  if (state.busy) return;

  if (action === 'refresh') await refresh();
  else if (action === 'start') await runAction('启动 SSHD', 'start');
  else if (action === 'stop') await runAction('停止 SSHD', 'stop');
  else if (action === 'restart') await runAction('重启 SSHD', 'restart');
  else if (action === 'doctor') await runAction('运行 doctor', 'doctor', [], false, true);
  else if (action === 'logs') await runAction('查看日志', 'logs', [], false, true);
  else if (action === 'output') {
    state.sheet = { kind: 'output', title: '最近输出' };
    render();
  } else if (action === 'submit-port') await submitPort();
  else if (action === 'submit-listen') await submitListen();
  else if (action === 'submit-password') await submitPassword();
  else if (action === 'toggle-autostart') await runAction('切换自启', 'set-autostart', [state.status?.autostart ? '0' : '1']);
  else if (action === 'copy-connect') await copyText(connectCommand(), 'SSH 命令');
  else if (action === 'copy-forward') await copyText(forwardCommand(), 'adb forward 命令');
});

async function boot(): Promise<void> {
  restoreUi();
  render();
  await loadConfig();
  await refresh();
}

void boot();
