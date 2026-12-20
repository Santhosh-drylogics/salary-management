import Alert from '@mui/material/Alert'

export function ErrorBanner({ error }: { error: string | null }) {
  return error ? <Alert severity="error" sx={{ mb: 3 }}>{error}</Alert> : null
}
