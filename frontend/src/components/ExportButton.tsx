import FileDownloadOutlined from '@mui/icons-material/FileDownloadOutlined'
import Alert from '@mui/material/Alert'
import Button, { type ButtonProps } from '@mui/material/Button'
import LinearProgress from '@mui/material/LinearProgress'
import Snackbar from '@mui/material/Snackbar'
import Stack from '@mui/material/Stack'
import Typography from '@mui/material/Typography'
import { useJobPolling } from '../hooks/useJobPolling'
import type { ExportKind } from '../types'

interface Props extends Omit<ButtonProps, 'onClick'> {
  kind: ExportKind
  params?: Record<string, unknown>
  label: string
}

/** Starts a background export, shows progress, and downloads the file when ready. */
export function ExportButton({ kind, params, label, ...buttonProps }: Props) {
  const { state, start, reset } = useJobPolling()
  const running = state.phase === 'running'
  return (
    <>
      <Button
        variant="outlined" color="inherit" startIcon={<FileDownloadOutlined />} loading={running}
        onClick={() => void start(kind, params)} {...buttonProps}
        sx={{ whiteSpace: 'nowrap', flexShrink: 0, ...buttonProps.sx }}
      >
        {label}
      </Button>
      <Snackbar open={running} anchorOrigin={{ vertical: 'bottom', horizontal: 'right' }}>
        <Alert severity="info" icon={false} sx={{ width: 320 }}>
          <Stack spacing={1}>
            <Typography variant="body2">Preparing {label.toLowerCase()}…</Typography>
            <LinearProgress aria-label="Export progress" />
          </Stack>
        </Alert>
      </Snackbar>
      <Snackbar open={state.phase === 'done'} autoHideDuration={4000} onClose={reset} anchorOrigin={{ vertical: 'bottom', horizontal: 'right' }}>
        <Alert severity="success" onClose={reset}>Downloaded {state.phase === 'done' ? state.job.filename : ''}</Alert>
      </Snackbar>
      <Snackbar open={state.phase === 'error'} onClose={reset} anchorOrigin={{ vertical: 'bottom', horizontal: 'right' }}>
        <Alert severity="error" onClose={reset}>{state.phase === 'error' ? state.message : ''}</Alert>
      </Snackbar>
    </>
  )
}
