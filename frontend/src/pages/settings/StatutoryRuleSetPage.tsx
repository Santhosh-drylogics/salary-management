import ContentCopyOutlined from '@mui/icons-material/ContentCopyOutlined'
import Alert from '@mui/material/Alert'
import Box from '@mui/material/Box'
import Button from '@mui/material/Button'
import Card from '@mui/material/Card'
import CardContent from '@mui/material/CardContent'
import CardHeader from '@mui/material/CardHeader'
import CircularProgress from '@mui/material/CircularProgress'
import Divider from '@mui/material/Divider'
import Stack from '@mui/material/Stack'
import Tab from '@mui/material/Tab'
import Table from '@mui/material/Table'
import TableBody from '@mui/material/TableBody'
import TableCell from '@mui/material/TableCell'
import TableContainer from '@mui/material/TableContainer'
import TableHead from '@mui/material/TableHead'
import TableRow from '@mui/material/TableRow'
import Tabs from '@mui/material/Tabs'
import TextField from '@mui/material/TextField'
import Tooltip from '@mui/material/Tooltip'
import Typography from '@mui/material/Typography'
import { useState } from 'react'
import { useNavigate, useParams } from 'react-router-dom'
import { api } from '../../api/client'
import { ConfirmDialog } from '../../components/ConfirmDialog'
import { ErrorBanner } from '../../components/ErrorBanner'
import { Label } from '../../components/Label'
import { PageHeader } from '../../components/PageHeader'
import { useApi } from '../../hooks/useApi'
import type { StatutoryRuleSet } from '../../types'
import { formatDateTime } from '../../utils/format'
import { errorDetails, errorMessages } from './apiErrors'
import { RuleSetEditorContext, type RuleSetEditorState } from './ruleSetContext'
import { ContributionsSection, GeneralSection, IncomeTaxSection, ProfessionalTaxSection } from './RuleSetSections'
import { formatValue, hasErrorUnder, pointerErrors, setAt, STATUS_COLOR, type IndiaParams } from './ruleSetParams'

const TABS = [
  { key: 'general', label: 'General', prefixes: ['/unverified', '/source_notes', '/proration'] },
  { key: 'contributions', label: 'PF, ESI & gratuity', prefixes: ['/pf', '/esi', '/gratuity'] },
  { key: 'pt', label: 'Professional tax', prefixes: ['/professional_tax'] },
  { key: 'income_tax', label: 'Income tax', prefixes: ['/income_tax'] },
  { key: 'json', label: 'Advanced: raw JSON', prefixes: [] },
] as const
type TabKey = (typeof TABS)[number]['key']

export function StatutoryRuleSetPage() {
  const { id } = useParams()
  const { data, error, reload } = useApi(() => api.get<StatutoryRuleSet>(`/statutory_rule_sets/${id}`), [id])
  return (
    <>
      <ErrorBanner error={error} />
      {data && data.id === Number(id)
        ? <RuleSetEditor key={data.id} ruleSet={data} onChanged={reload} />
        : !error && <Box sx={{ py: 10, textAlign: 'center' }}><CircularProgress /></Box>}
    </>
  )
}

const stringify = (v: unknown) => JSON.stringify(v, null, 2)

function RuleSetEditor({ ruleSet, onChanged }: { ruleSet: StatutoryRuleSet; onChanged: () => void }) {
  const navigate = useNavigate()
  const readOnly = ruleSet.status !== 'draft'
  const [params, setParams] = useState<IndiaParams>(() => (ruleSet.params ?? {}) as unknown as IndiaParams)
  const [notes, setNotes] = useState(ruleSet.notes ?? '')
  const [jsonText, setJsonText] = useState(() => stringify(ruleSet.params ?? {}))
  const [jsonError, setJsonError] = useState<string | null>(null)
  const [tab, setTab] = useState<TabKey>('general')
  const [saving, setSaving] = useState(false)
  const [messages, setMessages] = useState<string[]>([])
  const [fieldErrors, setFieldErrors] = useState<Record<string, string>>({})
  const [notice, setNotice] = useState<string | null>(null)
  const [confirm, setConfirm] = useState<'activate' | 'delete' | null>(null)

  // Saved state follows the server copy (refreshed after save/activate).
  const [savedJson, setSavedJson] = useState(() => JSON.stringify(ruleSet.params ?? {}))
  const [savedNotes, setSavedNotes] = useState(ruleSet.notes ?? '')
  const dirty = !readOnly && (JSON.stringify(params) !== savedJson || notes !== savedNotes || !!jsonError)
  const diff = ruleSet.diff_from_active ?? []

  function changeParams(next: IndiaParams) {
    setParams(next)
    setJsonText(stringify(next))
    setJsonError(null)
    setNotice(null)
  }

  function changeJson(text: string) {
    setJsonText(text)
    setNotice(null)
    try {
      const parsed: unknown = JSON.parse(text)
      if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) throw new Error('The rule set must be a JSON object')
      setParams(parsed as IndiaParams)
      setJsonError(null)
    } catch (e) {
      setJsonError(e instanceof Error ? e.message : 'Invalid JSON')
    }
  }

  const editor: RuleSetEditorState = {
    params,
    set: (path, value) => changeParams(setAt(params, path, value)),
    readOnly,
    errors: fieldErrors,
  }

  function showError(err: unknown) {
    const details = errorDetails(err)
    const paramErrors = details.params ?? []
    const others = Object.entries(details).filter(([k]) => k !== 'params').flatMap(([k, v]) => (k === 'base' ? v : v.map((m) => `${k.replace(/_/g, ' ')} ${m}`)))
    const list = [...paramErrors, ...others]
    setMessages(list.length ? list : errorMessages(err))
    setFieldErrors(pointerErrors(paramErrors))
  }

  async function save() {
    setSaving(true)
    setMessages([])
    setFieldErrors({})
    setNotice(null)
    try {
      const saved = await api.patch<StatutoryRuleSet>(`/statutory_rule_sets/${ruleSet.id}`, {
        statutory_rule_set: { params, notes: notes.trim() || null },
      })
      // Adopt the server copy (jsonb may reorder keys) so "unsaved changes" compares like with like.
      const savedParams = (saved.params ?? params) as IndiaParams
      setParams(savedParams)
      setJsonText(stringify(savedParams))
      setSavedJson(JSON.stringify(savedParams))
      setSavedNotes(saved.notes ?? '')
      setNotes(saved.notes ?? '')
      setNotice('Draft saved.')
      onChanged()
    } catch (err) {
      showError(err)
    } finally {
      setSaving(false)
    }
  }

  async function activate() {
    setConfirm(null)
    setMessages([])
    try {
      await api.post(`/statutory_rule_sets/${ruleSet.id}/activate`)
      setNotice(`v${ruleSet.version} is now the active rule set for FY ${ruleSet.financial_year}.`)
      onChanged()
    } catch (err) {
      showError(err)
    }
  }

  async function destroy() {
    setConfirm(null)
    setMessages([])
    try {
      await api.delete(`/statutory_rule_sets/${ruleSet.id}`)
      navigate('/statutory')
    } catch (err) {
      showError(err)
    }
  }

  async function newDraft() {
    setMessages([])
    try {
      const created = await api.post<StatutoryRuleSet>('/statutory_rule_sets', {
        copy_from_id: ruleSet.id, statutory_rule_set: { notes: `Copied from v${ruleSet.version}` },
      })
      navigate(`/statutory/${created.id}`)
    } catch (err) {
      showError(err)
    }
  }

  const tabHasError = (prefixes: readonly string[]) => prefixes.some((p) => hasErrorUnder(fieldErrors, p))

  return (
    <>
      <PageHeader
        title={`FY ${ruleSet.financial_year} · v${ruleSet.version}`}
        subtitle={
          <Stack component="span" direction="row" spacing={0.5} sx={{ display: 'inline-flex', alignItems: 'center', flexWrap: 'wrap', gap: 0.5 }}>
            <Label color={STATUS_COLOR[ruleSet.status]}>{ruleSet.status}</Label>
            {ruleSet.unverified && <Label color="warning">Unverified</Label>}
            {ruleSet.in_use && <Label color="primary">In use</Label>}
            <span>
              Created by {ruleSet.created_by?.name ?? 'System'} on {formatDateTime(ruleSet.created_at)}
              {ruleSet.activated_at && <> · activated by {ruleSet.activated_by?.name ?? 'System'} on {formatDateTime(ruleSet.activated_at)}</>}
            </span>
          </Stack>
        }
        action={
          <>
            <Button variant="outlined" color="inherit" onClick={() => navigate('/statutory')}>Back</Button>
            {readOnly ? (
              <Button variant="contained" color="inherit" startIcon={<ContentCopyOutlined />} onClick={newDraft}>New draft from this version</Button>
            ) : (
              <>
                <Button color="error" onClick={() => setConfirm('delete')}>Delete draft</Button>
                <Button variant="outlined" color="inherit" loading={saving} disabled={!!jsonError} onClick={save}>Save draft</Button>
                <Tooltip title={dirty ? 'Save your changes first' : ''}>
                  <span>
                    <Button variant="contained" color="inherit" disabled={dirty} onClick={() => setConfirm('activate')}>Activate</Button>
                  </span>
                </Tooltip>
              </>
            )}
          </>
        }
      />

      {readOnly && (
        <Alert severity="info" sx={{ mb: 3 }}>
          Active and retired rule sets can’t be edited; create a new draft from this version to change values.
        </Alert>
      )}
      {notice && <Alert severity="success" sx={{ mb: 3 }} onClose={() => setNotice(null)}>{notice}</Alert>}
      {messages.length > 0 && (
        <Alert severity="error" sx={{ mb: 3 }}>
          <Typography variant="subtitle2">The rule set wasn’t saved</Typography>
          <Box component="ul" sx={{ m: 0, pl: 2 }}>{messages.map((m) => <li key={m}><code>{m}</code></li>)}</Box>
        </Alert>
      )}

      <Card sx={{ mb: 3 }}>
        <Tabs value={tab} onChange={(_, v: TabKey) => setTab(v)} variant="scrollable" sx={{ px: 2.5, boxShadow: (t) => `inset 0 -2px 0 0 ${t.palette.divider}` }}>
          {TABS.map((t) => {
            const bad = t.key === 'json' ? !!jsonError : tabHasError(t.prefixes)
            return <Tab key={t.key} value={t.key} label={bad ? `${t.label} •` : t.label} sx={bad ? { color: 'error.main' } : undefined} />
          })}
        </Tabs>
        <CardContent sx={{ pt: 3 }}>
          {jsonError && tab !== 'json' && (
            <Alert severity="warning" sx={{ mb: 3 }}>The raw JSON has an error, so these fields show the last valid values. Fix it on the Advanced tab.</Alert>
          )}
          <RuleSetEditorContext.Provider value={editor}>
            {tab === 'general' && <GeneralSection notes={notes} onNotes={(n) => { setNotes(n); setNotice(null) }} />}
            {tab === 'contributions' && <ContributionsSection />}
            {tab === 'pt' && <ProfessionalTaxSection />}
            {tab === 'income_tax' && <IncomeTaxSection />}
          </RuleSetEditorContext.Provider>
          {tab === 'json' && (
            <TextField
              fullWidth multiline minRows={20} maxRows={40} value={jsonText} disabled={readOnly}
              onChange={(e) => changeJson(e.target.value)}
              error={!!jsonError}
              helperText={jsonError ? `JSON error: ${jsonError}` : 'Edits here update the form, and the form updates this JSON.'}
              slotProps={{ htmlInput: { 'aria-label': 'Raw JSON', spellCheck: false, style: { fontFamily: 'monospace', fontSize: 13 } } }}
            />
          )}
        </CardContent>
      </Card>

      {ruleSet.status !== 'active' && (
        <Card>
          <CardHeader
            title="Changes from the active version"
            subheader={dirty ? 'Saved values only; save the draft to refresh this list.' : 'What activating this version would change.'}
          />
          <CardContent>
            <DiffTable diff={diff} />
          </CardContent>
        </Card>
      )}

      <ConfirmDialog
        open={confirm === 'activate'}
        title={`Activate FY ${ruleSet.financial_year} v${ruleSet.version}?`}
        confirmLabel="Activate"
        content={
          <Stack spacing={2}>
            <span>
              This becomes the rule set used for FY {ruleSet.financial_year} payroll and breakdowns, and <strong>retires the currently active version</strong>.
              Payroll runs already computed keep the version they used.
            </span>
            {ruleSet.unverified && (
              <Alert severity="warning">This version is still marked unverified. Turn that off once Finance has signed the values off.</Alert>
            )}
            <Divider />
            <DiffTable diff={diff} compact />
          </Stack>
        }
        onClose={() => setConfirm(null)}
        onConfirm={activate}
      />
      <ConfirmDialog
        open={confirm === 'delete'}
        title={`Delete draft v${ruleSet.version}?`}
        content="The draft and its values will be removed. This can’t be undone."
        onClose={() => setConfirm(null)}
        onConfirm={destroy}
      />
    </>
  )
}

function DiffTable({ diff, compact = false }: { diff: { path: string; from: unknown; to: unknown }[]; compact?: boolean }) {
  if (!diff.length) {
    return <Typography variant="body2" sx={{ color: 'text.secondary' }}>No differences from the active version.</Typography>
  }
  return (
    <TableContainer sx={{ maxHeight: compact ? 240 : 480 }}>
      <Table size="small" stickyHeader aria-label="Differences from the active version">
        <TableHead>
          <TableRow>
            <TableCell>Path</TableCell>
            <TableCell>Active version</TableCell>
            <TableCell>This version</TableCell>
          </TableRow>
        </TableHead>
        <TableBody>
          {diff.map((d) => (
            <TableRow key={d.path}>
              <TableCell sx={{ fontFamily: 'monospace', fontSize: 12 }}>{d.path}</TableCell>
              <TableCell sx={{ fontFamily: 'monospace', fontSize: 12, color: 'error.dark', wordBreak: 'break-all' }}>{formatValue(d.from)}</TableCell>
              <TableCell sx={{ fontFamily: 'monospace', fontSize: 12, color: 'success.dark', wordBreak: 'break-all' }}>{formatValue(d.to)}</TableCell>
            </TableRow>
          ))}
        </TableBody>
      </Table>
    </TableContainer>
  )
}
