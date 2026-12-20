import CheckCircleOutlined from '@mui/icons-material/CheckCircleOutlined'
import UploadFileOutlined from '@mui/icons-material/UploadFileOutlined'
import Alert from '@mui/material/Alert'
import Box from '@mui/material/Box'
import Button from '@mui/material/Button'
import Card from '@mui/material/Card'
import CardContent from '@mui/material/CardContent'
import CardHeader from '@mui/material/CardHeader'
import Stack from '@mui/material/Stack'
import Step from '@mui/material/Step'
import StepLabel from '@mui/material/StepLabel'
import Stepper from '@mui/material/Stepper'
import Table from '@mui/material/Table'
import TableBody from '@mui/material/TableBody'
import TableCell from '@mui/material/TableCell'
import TableContainer from '@mui/material/TableContainer'
import TableHead from '@mui/material/TableHead'
import TableRow from '@mui/material/TableRow'
import Typography from '@mui/material/Typography'
import { useRef, useState } from 'react'
import { Link as RouterLink } from 'react-router-dom'
import { api } from '../api/client'
import { DownloadButton } from '../components/DownloadButton'
import { ErrorBanner } from '../components/ErrorBanner'
import { PageHeader } from '../components/PageHeader'
import type { ImportResult } from '../types'
import { errorMessage } from '../utils/errors'

/**
 * One-time migration from HR's spreadsheets: download the template, fill
 * it, dry-run it (nothing is saved, every problem is listed), then commit
 * (all rows or none).
 */
export function ImportPage() {
  const input = useRef<HTMLInputElement>(null)
  const [file, setFile] = useState<File | null>(null)
  const [result, setResult] = useState<ImportResult | null>(null)
  const [busy, setBusy] = useState<'dry' | 'commit' | null>(null)
  const [error, setError] = useState<string | null>(null)

  const step = result?.committed ? 3 : result && result.errors.length === 0 ? 2 : file ? 1 : 0

  async function run(commit: boolean) {
    if (!file) return
    setBusy(commit ? 'commit' : 'dry')
    setError(null)
    try {
      const form = new FormData()
      form.append('file', file)
      form.append('commit', String(commit))
      setResult(await api.upload<ImportResult>('/imports', form))
    } catch (e) {
      setError(errorMessage(e))
    } finally {
      setBusy(null)
    }
  }

  function choose(f: File | null) {
    setFile(f)
    setResult(null)
    setError(null)
  }

  return (
    <>
      <PageHeader
        title="Import employees"
        subtitle="Move employees and their current CTC from your spreadsheets into the app in one go."
        action={<DownloadButton path="/imports/template" filename="employee-import-template.xlsx">Download template</DownloadButton>}
      />
      <Card sx={{ mb: 3 }}>
        <CardContent>
          <Stepper activeStep={step} alternativeLabel>
            {['Fill the template', 'Dry run', 'Commit', 'Done'].map((label) => (
              <Step key={label}><StepLabel>{label}</StepLabel></Step>
            ))}
          </Stepper>
        </CardContent>
      </Card>

      <Card sx={{ mb: 3 }}>
        <CardHeader title="Upload" subheader="Use the template's Employees sheet; its Instructions sheet explains every column." />
        <CardContent>
          <Box
            role="button" tabIndex={0} aria-label="Choose an .xlsx file"
            onClick={() => input.current?.click()}
            onKeyDown={(e) => { if (e.key === 'Enter' || e.key === ' ') input.current?.click() }}
            onDragOver={(e) => e.preventDefault()}
            onDrop={(e) => { e.preventDefault(); choose(e.dataTransfer.files[0] ?? null) }}
            sx={(t) => ({
              p: 5, textAlign: 'center', cursor: 'pointer', borderRadius: 1.5,
              border: `1px dashed ${t.palette.divider}`, bgcolor: 'background.neutral',
              '&:hover, &:focus-visible': { borderColor: 'primary.main', outline: 'none' },
            })}
          >
            <UploadFileOutlined sx={{ fontSize: 40, color: 'text.disabled' }} />
            <Typography variant="subtitle1" sx={{ mt: 1 }}>{file ? file.name : 'Drop the filled template here, or click to choose'}</Typography>
            <Typography variant="body2" sx={{ color: 'text.secondary' }}>.xlsx only</Typography>
            <input
              ref={input} type="file" hidden data-testid="import-file"
              accept=".xlsx,application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"
              onChange={(e) => choose(e.target.files?.[0] ?? null)}
            />
          </Box>
          <Stack direction="row" spacing={1.5} sx={{ mt: 2.5, justifyContent: 'flex-end' }}>
            <Button variant="outlined" color="inherit" disabled={!file || !!busy} loading={busy === 'dry'} onClick={() => void run(false)}>
              Dry run
            </Button>
            <Button
              variant="contained" color="inherit" loading={busy === 'commit'}
              disabled={!file || !!busy || !result || result.errors.length > 0 || result.committed}
              onClick={() => void run(true)}
            >
              Commit import
            </Button>
          </Stack>
        </CardContent>
      </Card>

      <ErrorBanner error={error} />
      {result && <ImportReport result={result} />}
    </>
  )
}

function ImportReport({ result }: { result: ImportResult }) {
  if (result.committed) {
    return (
      <Alert severity="success" icon={<CheckCircleOutlined />} action={<Button color="inherit" component={RouterLink} to="/employees">View employees</Button>}>
        Imported {result.created} employees. Compensations in the file are recorded as approved.
      </Alert>
    )
  }
  if (result.errors.length === 0) {
    return (
      <Alert severity="info">
        Dry run passed: {result.rows} rows are valid and nothing was saved. Commit to create {result.created} employees.
      </Alert>
    )
  }
  return (
    <Card>
      <CardHeader
        title={`${result.errors.length} problem${result.errors.length === 1 ? '' : 's'} in ${result.rows} rows`}
        subheader="Nothing was saved. Fix these rows in the spreadsheet and run the dry run again."
      />
      <TableContainer sx={{ maxHeight: 480 }}>
        <Table stickyHeader size="small" aria-label="Import problems">
          <TableHead>
            <TableRow>
              <TableCell width={90}>Row</TableCell>
              <TableCell width={200}>Column</TableCell>
              <TableCell>Problem</TableCell>
            </TableRow>
          </TableHead>
          <TableBody>
            {result.errors.map((e, i) => (
              <TableRow key={i}>
                <TableCell>{e.row}</TableCell>
                <TableCell><code>{e.field}</code></TableCell>
                <TableCell>{e.message}</TableCell>
              </TableRow>
            ))}
          </TableBody>
        </Table>
      </TableContainer>
    </Card>
  )
}
