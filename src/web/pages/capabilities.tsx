import { workspaceRoutes } from '../lib/routes';
import { LoadingState } from '../components/query-state';
import { useToast } from '../components/ui/toast';
import { useQuery } from '@tanstack/react-query';
import { Link } from 'react-router';
import { ArrowRight, Copy, RefreshCw } from 'lucide-react';
import { type Company } from '../lib/api';
import { readReadiness, type Readiness, type ReadinessSync } from '../lib/readiness-api';
import { ErrorNotice } from '../components/identity-shared';
import { Badge } from '../components/ui/badge';
import { Button } from '../components/ui/button';
import { Card, CardAction, CardContent, CardDescription, CardHeader, CardTitle } from '../components/ui/card';

const storeStatuses: Record<string, string> = {
  unverified: '待验证', verified: '只读验证通过', partial: '部分能力可用',
  attention: '需要检查', paused: '已暂停', disconnected: '已断开',
};
const syncNames: Record<string, string> = {
  chat: '会话同步', products: '商品同步', fbs_postings: 'FBS 包裹同步',
  fbo_postings: 'FBO 包裹同步', fbp_postings: 'FBP 包裹同步（Beta）',
};

type Tone = 'secondary' | 'outline' | 'destructive';
function syncState(sync: ReadinessSync, configured: boolean): { label: string; tone: Tone; detail: string } {
  if (!configured) return { label: '尚未配置', tone: 'destructive', detail: '同步运行时或凭证加密密钥未配置，需要在服务端完成配置。' };
  if (!sync.enabled) {
    if (sync.epoch === 0) return { label: '未启用', tone: 'outline', detail: '从未启用，可在店铺详情中开启。' };
    return {
      label: '已停止',
      tone: 'outline',
      detail: sync.lastError ? '上次同步异常，进度已保留，可在店铺详情中查看原因并恢复。' : '已手动停止，进度与已导入数据保留。',
    };
  }
  if (sync.blockedUntil && Date.parse(sync.blockedUntil) > Date.now()) return { label: '等待平台许可', tone: 'secondary', detail: '平台限制了读取频率，到期后自动继续。' };
  if (sync.lastError) return { label: '等待重试', tone: 'secondary', detail: '同步异常，进度已保留，可在店铺详情中查看原因。' };
  if (sync.running) return { label: '正在同步', tone: 'secondary', detail: '正在读取平台数据，进度会自动保存。' };
  return { label: '持续同步中', tone: 'secondary', detail: '后台会持续追赶新数据并刷新详情。' };
}

const variables = `# 本地写入 .dev.vars；线上配置为 Worker 变量或密钥，改完重启生效
OUTBOUND_ENABLED=true          # 人工回复发送（还需要店铺聊天回复能力）
AI_OUTBOUND_ENABLED=true       # AI 自动发送；同时需要 OUTBOUND_ENABLED`;

type Step = { name: string; detail: string; ready: boolean; blocked?: 'unconfigured' | 'disabled'; env?: string[]; to?: string; action?: string };

/** Global read-only dashboard. Source switches live in each store's detail page. */
export function CapabilitiesPage({ company }: { company: Company }) {
  const toast = useToast();
  const query = useQuery({ queryKey: ['readiness', company.id], queryFn: ({ signal }) => readReadiness(company.id, signal) });

  if (query.isPending) return <LoadingState>正在读取运行状态…</LoadingState>;
  if (query.isError || !query.data) return <div className="flex flex-col gap-3"><ErrorNotice error={query.error} /><Button className="w-fit" variant="outline" onClick={() => void query.refetch()}>重新读取运行状态</Button></div>;
  const data: Readiness = query.data;
  const deployment = data.deployment;

  const steps: Step[] = [
    { name: '回复策略', detail: data.policies.enabled ? `${data.policies.enabled} 条已启用，共 ${data.policies.total} 条草稿。` : data.policies.total ? `${data.policies.total} 条草稿尚未启用，AI 托管没有可执行策略。` : '还没有回复策略，AI 托管即使打开也不会自动回复。', ready: data.policies.enabled > 0, blocked: 'unconfigured', to: workspaceRoutes.policies, action: '配置策略' },
    { name: '知识库发布', detail: data.knowledge.published ? `${data.knowledge.published} 篇已发布，共 ${data.knowledge.total} 篇。` : data.knowledge.total ? `${data.knowledge.total} 篇存在草稿，但没有已发布版本，AI 无法引用。` : '还没有知识资料，AI 只能按策略通用回复。', ready: data.knowledge.published > 0, blocked: 'unconfigured', to: workspaceRoutes.knowledge, action: '管理知识' },
    { name: '人工回复发送', detail: deployment.outbound ? '可以在消息中心直接发送回复。' : '消息中心可以撰写草稿，但发送开关未开。', ready: deployment.outbound, blocked: 'disabled', env: ['OUTBOUND_ENABLED'] },
    { name: 'AI 托管接待', detail: !deployment.ai.modelConfigured ? '还没有在「公司设置 > AI 模型」保存可用连接，或缺少运行绑定。' : !deployment.ai.pricesConfigured ? '模型连接已保存，但价格或执行限制不完整。' : '执行配置已保存；每次接待仍需已发布策略及当前店铺权限。', ready: deployment.ai.enabled && deployment.ai.pricesConfigured, blocked: 'unconfigured', to: `${workspaceRoutes.settings}?section=model`, action: '配置模型' },
    { name: 'AI 自动发送', detail: deployment.aiOutbound && deployment.outbound ? '服务端发送开关已开；仍需公司显式授权、策略与店铺发送许可。' : '服务端不允许 AI 自动外发；AI 不会直接回复买家。', ready: deployment.aiOutbound && deployment.outbound, blocked: 'disabled', env: ['AI_OUTBOUND_ENABLED', 'OUTBOUND_ENABLED'] },
  ];
  const readySteps = steps.filter(step => step.ready).length;
  const syncs = data.stores.flatMap(store => store.sync);
  const disabledDeployment = steps.filter(step => step.env && !step.ready).length;

  return <>
    <div className="flex flex-wrap items-start justify-between gap-4">
      <div className="flex flex-col gap-2">
        <h1 className="page-title">运行状态</h1>
        <p className="text-sm leading-6 text-muted-foreground">全局只读总览。同步开关、凭证检查和发送授权都在对应店铺详情里处理。</p>
      </div>
      <Button variant="outline" disabled={query.isFetching} onClick={() => void query.refetch()}><RefreshCw data-icon="inline-start" />刷新状态</Button>
    </div>

    <section aria-labelledby="readiness-summary" className="grid gap-3 sm:grid-cols-3">
      <Card className="gap-2"><CardHeader className="pb-0"><CardDescription>接待准备</CardDescription><CardTitle className="text-2xl tabular-nums">{readySteps} / {steps.length}</CardTitle></CardHeader><CardContent><p className="text-xs leading-5 text-muted-foreground">{readySteps === steps.length ? '配置项已齐备；权限与执行条件仍会逐次验证。' : `还有 ${steps.length - readySteps} 项未就绪，其中 ${disabledDeployment} 项需要部署配置。`}</p></CardContent></Card>
      <Card className="gap-2"><CardHeader className="pb-0"><CardDescription>数据同步</CardDescription><CardTitle className="text-2xl tabular-nums">{syncs.filter(sync => sync.enabled).length} / {syncs.length}</CardTitle></CardHeader><CardContent><p className="text-xs leading-5 text-muted-foreground">{data.stores.length ? `覆盖 ${data.stores.length} 家店铺。` : '还没有店铺，先在店铺管理里连接。'}</p></CardContent></Card>
      <Card className="gap-2"><CardHeader className="pb-0"><CardDescription>已发布知识</CardDescription><CardTitle className="text-2xl tabular-nums">{data.knowledge.published} / {data.knowledge.total}</CardTitle></CardHeader><CardContent><p className="text-xs leading-5 text-muted-foreground">只有已发布版本会被 AI 引用。</p></CardContent></Card>
    </section>

    <section className="flex flex-col gap-4">
      <div className="flex flex-wrap items-baseline justify-between gap-2">
        <h2 className="text-base font-semibold">店铺同步总览</h2>
        <p className="text-xs text-muted-foreground">这里只查看状态，操作请进入店铺详情</p>
      </div>
      {!data.stores.length ? <p className="text-sm text-muted-foreground">还没有店铺。<Button variant="link" className="h-auto p-0" render={<Link to={workspaceRoutes.stores} />}>去连接店铺</Button></p>
        : data.stores.map(store => <Card key={store.id}>
          <CardHeader>
            <CardTitle><h3 className="text-base">{store.name}</h3></CardTitle>
            <CardAction><Button size="sm" variant="ghost" render={<Link to={`${workspaceRoutes.stores}?store=${store.id}`} />}>店铺详情<ArrowRight data-icon="inline-end" /></Button></CardAction>
            <CardDescription>Ozon · Client ID {store.platformStoreId} · {storeStatuses[store.status] ?? store.status}</CardDescription>
          </CardHeader>
          <CardContent className="flex flex-col divide-y">
            {store.sync.map(sync => {
              const state = syncState(sync, deployment.sync);
              return <div key={sync.source} className="flex flex-wrap items-center gap-x-4 gap-y-2 py-3 first:pt-0 last:pb-0">
                <div className="flex min-w-0 flex-1 flex-col gap-1">
                  <div className="flex flex-wrap items-center gap-2"><span className="text-sm font-medium">{syncNames[sync.source] ?? sync.source}</span><Badge variant={state.tone}>{state.label}</Badge></div>
                  <p className="text-xs leading-5 text-muted-foreground">{state.detail}</p>
                  <p className="text-xs text-muted-foreground">最近完成读取：{sync.lastSuccessAt ? new Date(sync.lastSuccessAt).toLocaleString('zh-CN') : '尚未完成'}</p>
                </div>
              </div>;
            })}
          </CardContent>
        </Card>)}
    </section>

    <section className="flex flex-col gap-4">
      <div className="flex flex-wrap items-baseline justify-between gap-2">
        <h2 className="text-base font-semibold">接待能力</h2>
        <p className="text-xs text-muted-foreground">自上而下依次就绪，AI 才能接手</p>
      </div>
      <div className="surface-card divide-y overflow-hidden p-0">
        {steps.map(step => <div key={step.name} className="flex flex-wrap items-center gap-x-4 gap-y-2 bg-card p-4">
          <div className="flex min-w-0 flex-1 flex-col gap-1">
            <div className="flex flex-wrap items-center gap-2"><span className="text-sm font-medium">{step.name}</span>
              <Badge variant={step.ready ? 'secondary' : step.blocked === 'disabled' ? 'outline' : 'destructive'}>{step.ready ? '已就绪' : step.blocked === 'unconfigured' ? '缺少配置' : '未启用'}</Badge>
            </div>
            <p className="text-xs leading-5 text-muted-foreground">{step.detail}</p>
            {!!step.env?.length && !step.ready && <p className="font-mono text-xs text-muted-foreground">{step.env.join(' · ')}</p>}
          </div>
          {step.to && <Button size="sm" variant="ghost" render={<Link to={step.to} />}>{step.action}<ArrowRight data-icon="inline-end" /></Button>}
        </div>)}
      </div>
    </section>

    <section className="flex flex-col gap-3">
      <h2 className="text-base font-semibold">部署配置</h2>
      <p className="text-sm leading-6 text-muted-foreground">下面这些能力不会在界面里出现开关：它们决定消息能否真正发到 Ozon、模型能否被调用。本地写在 <code className="rounded bg-muted px-1 py-0.5 text-xs">.dev.vars</code>，线上配置为 Worker 变量或密钥，修改后需要重启或重新部署。</p>
      <div className="relative overflow-x-auto rounded-[1.25rem] border border-border/70 bg-muted/40 p-4">
        <pre className="text-xs leading-6"><code>{variables}</code></pre>
        <Button size="sm" variant="outline" className="absolute right-3 top-3" onClick={() => { const clipboard = navigator.clipboard; if (!clipboard) { toast.error('无法复制', '当前浏览器不允许访问剪贴板，请手动选择文本复制。'); return; } void clipboard.writeText(variables).then(() => toast.success('已复制', '部署配置片段已复制到剪贴板。'), () => toast.error('无法复制', '浏览器拒绝了剪贴板访问，请手动选择文本复制。')); }}><Copy data-icon="inline-start" />复制</Button>
      </div>
      <p className="text-xs leading-5 text-muted-foreground">开启后仍需逐项核对：AI 接待需要已审核的模型价格与回复策略，自动发送还需要店铺的聊天回复能力。任何一项缺失时，界面会显示「缺少配置」而不是「已就绪」。</p>
    </section>
  </>;
}
