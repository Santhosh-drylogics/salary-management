import FileDownloadOutlined from '@mui/icons-material/FileDownloadOutlined'
import Alert from '@mui/material/Alert'
import Button, { type ButtonProps } from '@mui/material/Button'
import Snackbar from '@mui/material/Snackbar'
import { useState } from 'react'
import { api } from '../api/client'
import { errorMessage } from '../utils/errors'

interface Props extends Omit<ButtonProps, 'onClick' | 'href'> {
  /** API path (without /api/v1), e.g. /employees/1/breakdown.xlsx */
  path: string
  filename: string
}

/** Downloads a file the API generates synchronously (breakdown .xlsx/.pdf, payslip). */
export function DownloadButton({ path, filename, children, ...buttonProps }: Props) {
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const onClick = async () => {
    setBusy(true)
    setError(null)
    try {
      await api.download(path, filename)
    } catch (e) {
      setError(errorMessage(e))
    } finally {
      setBusy(false)
    }
  }
  return (
    <>
      <Button variant="outlined" color="inherit" startIcon={<FileDownloadOutlined />} loading={busy} onClick={() => void onClick()} {...buttonProps}>
        {children}
      </Button>
      <Snackbar open={!!error} onClose={() => setError(null)} anchorOrigin={{ vertical: 'bottom', horizontal: 'right' }}>
        <Alert severity="error" onClose={() => setError(null)}>{error}</Alert>
      </Snackbar>
    </>
  )
}
