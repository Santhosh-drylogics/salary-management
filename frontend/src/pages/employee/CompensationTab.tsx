import Add from '@mui/icons-material/Add'
import Button from '@mui/material/Button'
import Card from '@mui/material/Card'
import CardHeader from '@mui/material/CardHeader'
import Stack from '@mui/material/Stack'
import Table from '@mui/material/Table'
import TableBody from '@mui/material/TableBody'
import TableCell from '@mui/material/TableCell'
import TableContainer from '@mui/material/TableContainer'
import TableHead from '@mui/material/TableHead'
import TableRow from '@mui/material/TableRow'
import Typography from '@mui/material/Typography'
import { useState } from 'react'
import { api } from '../../api/client'
import { useAuth } from '../../auth/AuthContext'
import { Can } from '../../components/Can'
import { ConfirmDialog } from '../../components/ConfirmDialog'
import { DownloadButton } from '../../components/DownloadButton'
import { ErrorBanner } from '../../components/ErrorBanner'
import { Label } from '../../components/Label'
import { useApi } from '../../hooks/useApi'
import type { Compensation, Employee } from '../../types'
import { errorMessage } from '../../utils/errors'
import { formatDate, formatMoney } from '../../utils/format'
import { CompensationDialog } from './CompensationDialog'

export function CompensationTab({ employee, onChanged }: { employee: Employee; onChanged: () => void }) {
  const { user, can } = useAuth()
  const list = useApi(() => api.get<{ data: Compensation[] }>(`/employees/${employee.id}/compensations`), [employee.id])
  const [actionError, setActionError] = useState<string | null>(null)
  const [dialog, setDialog] = useState<{ compensation?: Compensation } | null>(null)
  const [withdrawing, setWithdrawing] = useState<Compensation | null>(null)
  const [busyId, setBusyId] = useState<number | null>(null)

  function refresh() {
    list.reload()
    onChanged()
  }

  async function act(id: number, fn: () => Promise<unknown>) {
    setActionError(null)
    setBusyId(id)
    try {
      await fn()
      refresh()
    } catch (err) {
      setActionError(errorMessage(err))
    } finally {
      setBusyId(null)
    }
  }

  const rows = list.data?.data ?? []

  return (
    <Card>
      <CardHeader
        title="Compensation history"
        subheader="Revisions need approval by someone other than the proposer."
        action={
          <Can permission="salaries.create">
            <Button variant="contained" color="inherit" startIcon={<Add />} onClick={() => setDialog({})}>Propose revision</Button>
          </Can>
        }
      />
      <Stack sx={{ px: 3, pt: 2 }}>
        <ErrorBanner error={list.error ?? actionError} />
      </Stack>
      <TableContainer sx={{ mt: 1 }}>
        <Table sx={{ minWidth: 960 }}>
          <TableHead>
            <TableRow>
              <TableCell>Effective from</TableCell>
              <TableCell align="right">Annual CTC</TableCell>
              <TableCell align="right">Monthly</TableCell>
              <TableCell>Structure</TableCell>
              <TableCell>Status</TableCell>
              <TableCell>Proposed by</TableCell>
              <TableCell>Approved by</TableCell>
              <TableCell align="right">Actions</TableCell>
            </TableRow>
          </TableHead>
          <TableBody>
            {rows.map((c) => {
              const pending = c.status === 'pending'
              // Maker-checker: the proposer never sees Approve on their own proposal.
              const canApprove = pending && can('salaries.approve') && c.created_by?.id !== user?.id
              const file = `${employee.employee_code}-${c.effective_from}-salary-breakdown`
              return (
                <TableRow key={c.id} hover>
                  <TableCell>{formatDate(c.effective_from)}</TableCell>
                  <TableCell align="right" sx={{ fontVariantNumeric: 'tabular-nums', fontWeight: 600 }}>{formatMoney(c.annual_ctc, c.currency)}</TableCell>
                  <TableCell align="right" sx={{ fontVariantNumeric: 'tabular-nums' }}>{formatMoney(c.monthly_ctc, c.currency)}</TableCell>
                  <TableCell>
                    {c.salary_structure ? (
                      <>
                        {c.salary_structure.name}
                        <Typography component="span" variant="caption" sx={{ color: 'text.disabled', ml: 0.75 }}>v{c.salary_structure.version}</Typography>
                      </>
                    ) : '—'}
                  </TableCell>
                  <TableCell><Label color={pending ? 'warning' : 'success'}>{c.status}</Label></TableCell>
                  <TableCell>{c.created_by?.name ?? '—'}</TableCell>
                  <TableCell>
                    {c.approved_by?.name ?? '—'}
                    {c.approved_at && <Typography variant="caption" component="div" sx={{ color: 'text.secondary' }}>{formatDate(c.approved_at)}</Typography>}
                  </TableCell>
                  <TableCell align="right">
                    <Stack direction="row" spacing={1} useFlexGap sx={{ justifyContent: 'flex-end', flexWrap: 'wrap' }}>
                      {pending && (
                        <Can permission="salaries.update">
                          <Button size="small" color="inherit" onClick={() => setDialog({ compensation: c })}>Edit</Button>
                          <Button size="small" color="error" onClick={() => setWithdrawing(c)}>Withdraw</Button>
                        </Can>
                      )}
                      {canApprove && (
                        <Button size="small" variant="contained" color="inherit" loading={busyId === c.id}
                          onClick={() => void act(c.id, () => api.post(`/compensations/${c.id}/approve`))}>
                          Approve
                        </Button>
                      )}
                      <DownloadButton size="small" path={`/compensations/${c.id}/breakdown.xlsx`} filename={`${file}.xlsx`} aria-label={`Download Excel breakdown for ${c.effective_from}`}>
                        Excel
                      </DownloadButton>
                      <DownloadButton size="small" path={`/compensations/${c.id}/breakdown.pdf`} filename={`${file}.pdf`} aria-label={`Download PDF breakdown for ${c.effective_from}`}>
                        PDF
                      </DownloadButton>
                    </Stack>
                  </TableCell>
                </TableRow>
              )
            })}
            {list.data && rows.length === 0 && (
              <TableRow>
                <TableCell colSpan={8} sx={{ py: 6, textAlign: 'center', color: 'text.secondary' }}>
                  No compensation recorded yet.
                </TableCell>
              </TableRow>
            )}
          </TableBody>
        </Table>
      </TableContainer>

      {dialog && (
        <CompensationDialog
          employee={employee}
          compensation={dialog.compensation}
          onClose={() => setDialog(null)}
          onSaved={() => { setDialog(null); refresh() }}
        />
      )}
      <ConfirmDialog
        open={!!withdrawing}
        title="Withdraw revision?"
        content={withdrawing && `The pending revision to ${formatMoney(withdrawing.annual_ctc, withdrawing.currency)} effective ${formatDate(withdrawing.effective_from)} will be removed.`}
        confirmLabel="Withdraw"
        onClose={() => setWithdrawing(null)}
        onConfirm={() => {
          const c = withdrawing
          setWithdrawing(null)
          if (c) void act(c.id, () => api.delete(`/compensations/${c.id}`))
        }}
      />
    </Card>
  )
}
