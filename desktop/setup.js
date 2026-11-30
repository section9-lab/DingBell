const form = document.getElementById('setup-form');
const errorNotice = document.getElementById('error');
const progress = document.getElementById('progress');
const submit = document.getElementById('submit');

function showError(message) {
  errorNotice.textContent = message;
  errorNotice.hidden = false;
}

function setBusy(busy) {
  submit.disabled = busy;
  progress.hidden = !busy;
  submit.textContent = busy ? '正在创建…' : '创建并进入工作区';
  for (const input of form.querySelectorAll('input')) input.disabled = busy;
}

form.addEventListener('submit', async event => {
  event.preventDefault();
  errorNotice.hidden = true;
  if (!form.reportValidity()) return;
  if (!window.dingbellSetup) {
    showError('桌面接口未加载，请重新启动应用。');
    return;
  }
  const data = new FormData(form);
  setBusy(true);
  try {
    const result = await window.dingbellSetup.provision({
      email: String(data.get('email') ?? ''),
      name: String(data.get('name') ?? ''),
      workspaceName: String(data.get('workspaceName') ?? ''),
      password: String(data.get('password') ?? ''),
    });
    if (result?.ok) {
      // The main process starts the local server and opens the workspace.
      window.close();
      return;
    }
    showError(result?.error ?? '创建账号失败，请重试。');
  } catch {
    showError('创建账号失败，请重试。');
  } finally {
    setBusy(false);
  }
});
