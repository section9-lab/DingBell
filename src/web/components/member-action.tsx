import { useRef, useState } from 'react';
import { ApiError } from '../lib/api';
import { removeMember, type MemberRole } from '../lib/membership-api';
import { ErrorNotice } from './identity-shared';
import { Button } from './ui/button';
import { Dialog, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle } from './ui/dialog';
import { useToast } from './ui/toast';
import { Spinner } from './ui/spinner';

export type SelectedMember = { id: string; userId: string; name: string; email: string; role: MemberRole };

/**
 * Removal is the only membership operation. Roles are gone, so there is no
 * promotion dialog and no owner password confirmation any more.
 */
export function MemberAction({ companyId, member, self, close, refresh }: {
  companyId: string; member: SelectedMember; self: boolean;
  close: () => void; refresh: (notice?: unknown) => Promise<void>;
}) {
  const [pending, setPending] = useState(false);
  const [error, setError] = useState<unknown>();
  const toast = useToast();
  const busy = useRef(false);
  async function submit() {
    if (busy.current) return;
    busy.current = true;
    setPending(true);
    setError(undefined);
    try {
      await removeMember(companyId, member.id, member.role);
      toast.success('成员已移除', `${member.name} 已无法访问这家公司。`);
      await refresh();
    } catch (cause) {
      if (cause instanceof ApiError && ['MEMBER_CHANGED', 'INVALID_REQUEST'].includes(cause.code)) {
        setError(cause);
        busy.current = false;
        setPending(false);
      } else {
        // The write may have committed. Never replay it.
        await refresh(cause);
      }
    }
  }
  return <Dialog open onOpenChange={open => { if (!open && !busy.current) close(); }}>
    <DialogContent showCloseButton={false} className="max-h-[calc(100dvh-2rem)] overflow-y-auto">
      <DialogHeader>
        <DialogTitle>移除成员</DialogTitle>
        <DialogDescription className="break-words">{member.name} · {member.email}{self ? '（你自己）' : ''}</DialogDescription>
      </DialogHeader>
      <form noValidate onSubmit={event => { event.preventDefault(); void submit(); }} aria-busy={pending} className="flex flex-col gap-4">
        {error != null && <ErrorNotice error={error} />}
        <p className="text-sm leading-6">移除后，对方将无法继续访问这家公司的工作区。账号、历史操作记录及其他公司的成员资格会保留。</p>
        {self && <p className="text-sm leading-6 text-muted-foreground">不能移除你自己。</p>}
        <DialogFooter>
          <Button type="button" variant="outline" disabled={pending} onClick={close}>取消</Button>
          <Button type="submit" variant="destructive" disabled={pending || self}>
            {pending && <Spinner aria-hidden="true" />}确认移除
          </Button>
        </DialogFooter>
      </form>
    </DialogContent>
  </Dialog>;
}
