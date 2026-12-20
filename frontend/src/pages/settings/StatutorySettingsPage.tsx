import AddOutlined from '@mui/icons-material/AddOutlined'
import ContentCopyOutlined from '@mui/icons-material/ContentCopyOutlined'
import Button from '@mui/material/Button'
import Card from '@mui/material/Card'
import CardHeader from '@mui/material/CardHeader'
import Dialog from '@mui/material/Dialog'
import DialogActions from '@mui/material/DialogActions'
import DialogContent from '@mui/material/DialogContent'
import DialogContentText from '@mui/material/DialogContentText'
import DialogTitle from '@mui/material/DialogTitle'
import IconButton from '@mui/material/IconButton'
import Stack from '@mui/material/Stack'
import Table from '@mui/material/Table'
import TableBody from '@mui/material/TableBody'
import TableCell from '@mui/material/TableCell'
import TableContainer from '@mui/material/TableContainer'
import TableHead from '@mui/material/TableHead'
import TableRow from '@mui/material/TableRow'
import TextField from '@mui/material/TextField'
import Tooltip from '@mui/material/Tooltip'
import Typography from '@mui/material/Typography'
import { useState } from 'react'
import { useNavigate } from 'react-router-dom'
import { api } from '../../api/client'
import { ErrorBanner } from '../../components/ErrorBanner'
import { Label } from '../../components/Label'
import { PageHeader } from '../../components/PageHeader'
import { useApi } from '../../hooks/useApi'
import type { StatutoryRuleSet } from '../../types'
import { formatDateTime, shiftFinancialYear } from '../../utils/format'
import { errorMessages } from './apiErrors'
import { STATUS_COLOR } from './ruleSetParams'

type NewDraft = { source: StatutoryRuleSet; newYear: boolean }

export function StatutorySettingsPage() {
  const navigate = useNavigate()
  const { data, error } = useApi(() => api.get<{ data: StatutoryRuleSet[] }>('/statutory_rule_sets'), [])
  const [creating, setCreating] = useState<NewDraft | null>(null)

  const sets = data?.data ?? []
  const years = [...new Set(sets.map((s) => s.financial_year))].sort().reverse()
  const latestActive = sets.filter((s) => s.status === 'active').sort((a, b) => b.financial_year.localeCompare(a.financial_year))[0]

  return (
    <>
      <PageHeader
        title="Statutory rules"
        subtitle="PF, ESI, gratuity, professional tax and income-tax parameters, versioned per financial year. Payroll runs keep the version they used."
        action={
          <Button
            variant="contained" color="inherit" startIcon={<AddOutlined />} disabled={!latestActive}
            onClick={() => latestActive && setCreating({ source: latestActive, newYear: true })}
          >
            New financial year
          </Button>
        }
      />
      <ErrorBanner error={error} />
      <Stack spacing={3}>
        {years.map((fy) => (
          <Card key={fy}>
            <CardHeader title={`FY ${fy}`} />
            <TableContainer sx={{ mt: 2 }}>
              <Table sx={{ minWidth: 900 }}>
                <TableHead>
                  <TableRow>
                    <TableCell>Version</TableCell>
                    <TableCell>Status</TableCell>
                    <TableCell>Notes</TableCell>
                    <TableCell>Created by</TableCell>
                    <TableCell>Activated</TableCell>
                    <TableCell />
                  </TableRow>
                </TableHead>
                <TableBody>
                  {sets.filter((s) => s.financial_year === fy).map((s) => (
                    <TableRow key={s.id} hover sx={{ cursor: 'pointer' }} onClick={() => navigate(`/statutory/${s.id}`)}>
                      <TableCell><Typography variant="subtitle2">v{s.version}</Typography></TableCell>
                      <TableCell>
                        <Stack direction="row" spacing={0.5}>
                          <Label color={STATUS_COLOR[s.status]}>{s.status}</Label>
                          {s.unverified && <Label color="warning">Unverified</Label>}
                          {s.in_use && <Label color="primary">In use</Label>}
                        </Stack>
                      </TableCell>
                      <TableCell sx={{ maxWidth: 360 }}>
                        <Typography variant="body2" noWrap title={s.notes ?? undefined} sx={{ color: s.notes ? 'text.primary' : 'text.disabled' }}>
                          {s.notes || '—'}
                        </Typography>
                      </TableCell>
                      <TableCell>
                        <Typography variant="body2">{s.created_by?.name ?? 'System'}</Typography>
                        <Typography variant="caption" sx={{ color: 'text.secondary' }}>{formatDateTime(s.created_at)}</Typography>
                      </TableCell>
                      <TableCell>
                        {s.activated_at ? (
                          <>
                            <Typography variant="body2">{s.activated_by?.name ?? 'System'}</Typography>
                            <Typography variant="caption" sx={{ color: 'text.secondary' }}>{formatDateTime(s.activated_at)}</Typography>
                          </>
                        ) : <Typography variant="body2" sx={{ color: 'text.disabled' }}>—</Typography>}
                      </TableCell>
                      <TableCell align="right">
                        <Tooltip title="New draft from this version">
                          <IconButton
                            aria-label={`New draft from v${s.version} (FY ${s.financial_year})`}
                            onClick={(e) => { e.stopPropagation(); setCreating({ source: s, newYear: false }) }}
                          >
                            <ContentCopyOutlined />
                          </IconButton>
                        </Tooltip>
                      </TableCell>
                    </TableRow>
                  ))}
                </TableBody>
              </Table>
            </TableContainer>
          </Card>
        ))}
        {data && !sets.length && (
          <Card sx={{ p: 6, textAlign: 'center', color: 'text.secondary' }}>No statutory rule sets yet.</Card>
        )}
      </Stack>

      {creating && (
        <NewDraftDialog
          {...creating}
          onClose={() => setCreating(null)}
          onCreated={(created) => navigate(`/statutory/${created.id}`)}
        />
      )}
    </>
  )
}

function NewDraftDialog({ source, newYear, onClose, onCreated }: NewDraft & {
  onClose: () => void
  onCreated: (created: StatutoryRuleSet) => void
}) {
  const [financialYear, setFinancialYear] = useState(() => shiftFinancialYear(source.financial_year, 1))
  const [notes, setNotes] = useState('')
  const [error, setError] = useState<string | null>(null)
  const [saving, setSaving] = useState(false)
  const fyValid = /^\d{4}-\d{2}$/.test(financialYear)

  async function create() {
    setSaving(true)
    setError(null)
    try {
      const created = await api.post<StatutoryRuleSet>('/statutory_rule_sets', {
        copy_from_id: source.id,
        statutory_rule_set: newYear ? { financial_year: financialYear, notes: notes.trim() || null } : { notes: notes.trim() || null },
      })
      onCreated(created)
    } catch (err) {
      setError(errorMessages(err).join('; '))
      setSaving(false)
    }
  }

  return (
    <Dialog open onClose={onClose} fullWidth maxWidth="sm">
      <DialogTitle>{newYear ? 'New financial year' : `New draft from FY ${source.financial_year} v${source.version}`}</DialogTitle>
      <DialogContent>
        <ErrorBanner error={error} />
        <DialogContentText sx={{ mb: 2 }}>
          {newYear
            ? <>Starts a draft for the new year with the values of FY {source.financial_year} v{source.version} (the latest active version). Update the slabs and rates, then activate it.</>
            : <>Creates an editable draft with the same values. The active version keeps applying until you activate the draft.</>}
        </DialogContentText>
        <Stack spacing={2}>
          {newYear && (
            <TextField
              label="Financial year" value={financialYear} onChange={(e) => setFinancialYear(e.target.value)}
              error={!fyValid} helperText={fyValid ? 'April to March, e.g. 2027-28' : 'Use the form 2027-28'}
            />
          )}
          <TextField label="Notes" multiline minRows={2} value={notes} onChange={(e) => setNotes(e.target.value)} placeholder="What changes in this version and why" />
        </Stack>
      </DialogContent>
      <DialogActions sx={{ p: 2.5 }}>
        <Button variant="outlined" color="inherit" onClick={onClose}>Cancel</Button>
        <Button variant="contained" color="inherit" loading={saving} disabled={newYear && !fyValid} onClick={create}>Create draft</Button>
      </DialogActions>
    </Dialog>
  )
}
