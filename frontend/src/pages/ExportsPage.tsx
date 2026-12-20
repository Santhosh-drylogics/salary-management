import DeleteOutlined from '@mui/icons-material/DeleteOutlined'
import FileDownloadOutlined from '@mui/icons-material/FileDownloadOutlined'
import Card from '@mui/material/Card'
import IconButton from '@mui/material/IconButton'
import LinearProgress from '@mui/material/LinearProgress'
import Stack from '@mui/material/Stack'
import Table from '@mui/material/Table'
import TableBody from '@mui/material/TableBody'
import TableCell from '@mui/material/TableCell'
import TableContainer from '@mui/material/TableContainer'
import TableHead from '@mui/material/TableHead'
import TableRow from '@mui/material/TableRow'
import Tooltip from '@mui/material/Tooltip'
import Typography from '@mui/material/Typography'
import { useState } from 'react'
import { api } from '../api/client'
import { ErrorBanner } from '../components/ErrorBanner'
import { Label } from '../components/Label'
import { PageHeader } from '../components/PageHeader'
import { useApi } from '../hooks/useApi'
import { useJobPolling } from '../hooks/useJobPolling'
import { usePolling } from '../hooks/usePolling'
import type { ExportFile } from '../types'
import { errorMessage } from '../utils/errors'
import { formatBytes, formatDateTime } from '../utils/format'

const KIND_LABEL: Record<ExportFile['kind'], string> = {
  payroll_register_xlsx: 'Payroll register (.xlsx)',
  bulk_breakdown_xlsx: 'Salary breakdowns (.xlsx)',
  bulk_breakdown_pdf: 'Salary breakdowns (PDFs, .zip)',
}
const STATUS_COLOR = { pending: 'default', processing: 'info', completed: 'success', failed: 'error' } as const

/** Files the user generated in the background. They are kept for 7 days. */
export function ExportsPage() {
  const { data, error, reload } = useApi(() => api.get<{ data: ExportFile[] }>('/exports'), [])
  const { download, state } = useJobPolling()
  const [actionError, setActionError] = useState<string | null>(null)
  const busy = data?.data.some((f) => f.status === 'pending' || f.status === 'processing') ?? false
  usePolling(reload, busy, 2000)

  async function remove(file: ExportFile) {
    try {
      await api.delete(`/exports/${file.id}`)
      reload()
    } catch (e) {
      setActionError(errorMessage(e))
    }
  }

  return (
    <>
      <PageHeader title="My exports" subtitle="Payroll registers and salary breakdowns you generated. Files are deleted after 7 days." />
      <ErrorBanner error={error ?? actionError ?? (state.phase === 'error' ? state.message : null)} />
      <Card>
        <TableContainer>
          <Table sx={{ minWidth: 760 }} aria-label="Exports">
            <TableHead>
              <TableRow>
                <TableCell>File</TableCell>
                <TableCell>Status</TableCell>
                <TableCell align="right">Rows</TableCell>
                <TableCell align="right">Size</TableCell>
                <TableCell>Requested</TableCell>
                <TableCell>Expires</TableCell>
                <TableCell align="right" />
              </TableRow>
            </TableHead>
            <TableBody>
              {data?.data.map((f) => (
                <TableRow key={f.id} hover>
                  <TableCell>
                    <Typography variant="subtitle2">{KIND_LABEL[f.kind]}</Typography>
                    <Typography variant="body2" sx={{ color: 'text.secondary' }}>{f.filename ?? '—'}</Typography>
                  </TableCell>
                  <TableCell>
                    {f.expired ? <Label>Expired</Label> : <Label color={STATUS_COLOR[f.status]}>{f.status}</Label>}
                    {f.status === 'processing' && <LinearProgress sx={{ mt: 1, width: 100 }} aria-label="Generating" />}
                    {f.error && <Typography variant="caption" sx={{ display: 'block', color: 'error.main' }}>{f.error}</Typography>}
                  </TableCell>
                  <TableCell align="right">{f.row_count ?? '—'}</TableCell>
                  <TableCell align="right">{formatBytes(f.byte_size)}</TableCell>
                  <TableCell>{formatDateTime(f.created_at)}</TableCell>
                  <TableCell>{formatDateTime(f.expires_at)}</TableCell>
                  <TableCell align="right">
                    <Stack direction="row" spacing={0.5} sx={{ justifyContent: 'flex-end' }}>
                      <Tooltip title="Download">
                        <span>
                          <IconButton aria-label={`Download ${f.filename ?? KIND_LABEL[f.kind]}`} disabled={f.status !== 'completed' || f.expired} onClick={() => void download(f)}>
                            <FileDownloadOutlined />
                          </IconButton>
                        </span>
                      </Tooltip>
                      <Tooltip title="Delete">
                        <IconButton aria-label={`Delete ${f.filename ?? KIND_LABEL[f.kind]}`} color="error" onClick={() => void remove(f)}>
                          <DeleteOutlined />
                        </IconButton>
                      </Tooltip>
                    </Stack>
                  </TableCell>
                </TableRow>
              ))}
              {data?.data.length === 0 && (
                <TableRow>
                  <TableCell colSpan={7} sx={{ py: 8, textAlign: 'center', color: 'text.secondary' }}>
                    No exports yet. Generate a payroll register from a payroll run, or salary breakdowns from the Employees page.
                  </TableCell>
                </TableRow>
              )}
            </TableBody>
          </Table>
        </TableContainer>
      </Card>
    </>
  )
}
