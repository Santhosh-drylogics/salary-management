import UploadFileOutlined from '@mui/icons-material/UploadFileOutlined'
import Button from '@mui/material/Button'
import Dialog from '@mui/material/Dialog'
import DialogActions from '@mui/material/DialogActions'
import DialogContent from '@mui/material/DialogContent'
import DialogTitle from '@mui/material/DialogTitle'
import Typography from '@mui/material/Typography'
import { useState } from 'react'
import { api } from '../../api/client'
import { ErrorBanner } from '../../components/ErrorBanner'
import type { PayrollRun } from '../../types'
import { errorMessage } from '../../utils/errors'

export function ReconcileDialog({ run, onClose }: { run: PayrollRun; onClose: () => void }) {
  const [file, setFile] = useState<File | null>(null)
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const [done, setDone] = useState(false)

  async function upload() {
    if (!file) return
    setBusy(true)
    setError(null)
    try {
      const form = new FormData()
      form.append('file', file)
      await api.uploadForFile(`/payroll_runs/${run.id}/reconciliation`, form, `reconciliation-${run.period.slice(0, 7)}.xlsx`)
      setDone(true)
    } catch (e) {
      setError(errorMessage(e))
    } finally {
      setBusy(false)
    }
  }

  return (
    <Dialog open onClose={onClose} fullWidth maxWidth="sm">
      <DialogTitle>Reconcile {run.label}</DialogTitle>
      <DialogContent>
        <Typography variant="body2" sx={{ color: 'text.secondary', mb: 2 }}>
          Upload HR’s spreadsheet for this month (.xlsx) with an <code>employee_code</code> column and component columns such as
          BASIC, HRA, PF_EE, GROSS and NET. You’ll get back a workbook comparing each figure with this run.
        </Typography>
        <ErrorBanner error={error} />
        <Button component="label" variant="outlined" color="inherit" startIcon={<UploadFileOutlined />}>
          {file ? file.name : 'Choose file'}
          <input
            hidden type="file" aria-label="Spreadsheet"
            accept=".xlsx,application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"
            onChange={(e) => { setFile(e.target.files?.[0] ?? null); setDone(false) }}
          />
        </Button>
        {done && <Typography variant="body2" sx={{ color: 'success.main', mt: 2 }}>Comparison workbook downloaded.</Typography>}
      </DialogContent>
      <DialogActions sx={{ p: 3, pt: 0 }}>
        <Button variant="outlined" color="inherit" onClick={onClose}>Close</Button>
        <Button variant="contained" color="inherit" loading={busy} disabled={!file} onClick={() => void upload()}>Compare</Button>
      </DialogActions>
    </Dialog>
  )
}
