import { test as base, expect, type Page } from '@playwright/test';
import { startLocalApplication } from '../fixtures/web-identity/local-app.ts';

type Application = Awaited<ReturnType<typeof startLocalApplication>>;
const test = base.extend<{ application: Application }>({
  application: async ({}, use) => {
    const application = await startLocalApplication(true, { mail: true, team: 'roles' });
    try { await use(application); } finally { await application.close(); }
  },
});

async function signIn(page: Page, application: Application, actor: 'owner' | 'admin' | 'member') {
  await page.goto(`${application.baseURL}/login`);
  await page.getByLabel('邮箱', { exact: true }).fill(`${actor}@example.invalid`);
  await page.getByRole('button',{name:'密码登录',exact:true}).click({timeout:1500}).catch(()=>{});await page.getByLabel('密码', { exact: true }).fill(application.password).catch(() => { throw new Error('Synthetic password input failed'); });
  await page.getByRole('button', { name: '登录', exact: true }).click();
  await page.getByRole('button', { name: '测试公司 A', exact: true }).click();
  await expect(page.getByRole('heading', { name: '公司工作区', exact: true })).toBeVisible();
  await page.getByRole('link', { name: '团队成员', exact: true }).click();
  await expect(page.getByRole('heading', { name: '团队成员', exact: true })).toBeVisible();
}

test('every member may invite a colleague and remove another member', async ({ page, application }) => {
  await signIn(page, application, 'member');
  // No role picker exists any more: invitations only carry an email address.
  await expect(page.getByLabel('公司角色')).toHaveCount(0);
  await page.getByLabel('成员邮箱', { exact: true }).fill('colleague@example.invalid');
  await page.getByRole('button', { name: '发送邀请', exact: true }).click();
  await expect(page.getByRole('status')).toContainText('邀请已提交');
  await expect(page.getByRole('cell', { name: 'colleague@example.invalid', exact: true })).toBeVisible();
  // Every member sees the same remove action, and roles are never displayed.
  await expect(page.getByRole('button', { name: /^修改 .* 的角色$/ })).toHaveCount(0);
  const adminRow = page.getByRole('row').filter({ hasText: 'admin@example.invalid' });
  await adminRow.getByRole('button', { name: '移除 Fixture Admin', exact: true }).click();
  const dialog = page.getByRole('dialog', { name: '移除成员', exact: true });
  await expect(dialog).toBeVisible();
  await dialog.getByRole('button', { name: '确认移除', exact: true }).click();
  await expect(page.getByRole('cell', { name: 'admin@example.invalid', exact: true })).toHaveCount(0);
});

test('a member cannot remove their own membership', async ({ page, application }) => {
  await signIn(page, application, 'member');
  const ownRow = page.getByRole('row').filter({ hasText: 'member@example.invalid' });
  await expect(ownRow.getByText('你自己', { exact: true })).toBeVisible();
  await expect(ownRow.getByRole('button', { name: '移除 Fixture Member', exact: true })).toHaveCount(0);
});
