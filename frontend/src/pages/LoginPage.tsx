import Visibility from '@mui/icons-material/Visibility'
import VisibilityOff from '@mui/icons-material/VisibilityOff'
import Alert from '@mui/material/Alert'
import Box from '@mui/material/Box'
import Button from '@mui/material/Button'
import Chip from '@mui/material/Chip'
import IconButton from '@mui/material/IconButton'
import InputAdornment from '@mui/material/InputAdornment'
import Stack from '@mui/material/Stack'
import { alpha } from '@mui/material/styles'
import TextField from '@mui/material/TextField'
import Typography from '@mui/material/Typography'
import { useState, type FormEvent } from 'react'
import { Navigate, useLocation, useNavigate } from 'react-router-dom'
import { useAuth } from '../auth/AuthContext'
import { Logo } from '../components/Logo'
import { errorMessage } from '../utils/errors'

const DEMO_USERS = ['superadmin', 'hradmin', 'hrmanager', 'hrexec', 'finance', 'depthead', 'auditor']

export function LoginPage() {
  const { user, login, sessionExpired } = useAuth()
  const navigate = useNavigate()
  const from = (useLocation().state as { from?: string } | null)?.from ?? '/'
  const [email, setEmail] = useState('')
  const [password, setPassword] = useState('')
  const [showPassword, setShowPassword] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const [busy, setBusy] = useState(false)

  if (user) return <Navigate to={from} replace />

  async function submit(e: FormEvent) {
    e.preventDefault()
    setBusy(true)
    setError(null)
    try {
      await login(email, password)
      navigate(from, { replace: true })
    } catch (err) {
      setError(errorMessage(err))
    } finally {
      setBusy(false)
    }
  }

  return (
    <Box sx={{ display: 'flex', minHeight: '100vh' }}>
      <Box
        sx={(t) => ({
          display: { xs: 'none', md: 'flex' }, flexDirection: 'column', justifyContent: 'center',
          width: 480, flexShrink: 0, px: 6, gap: 3,
          background: `linear-gradient(160deg, ${alpha(t.palette.primary.lighter, 0.6)}, ${t.palette.grey[100]} 60%)`,
        })}
      >
        <Logo />
        <Typography variant="h3">Salary management, without the spreadsheets.</Typography>
        <Typography sx={{ color: 'text.secondary' }}>
          Compensation, payroll and statutory compliance in one place, with access limited to exactly what each role needs.
        </Typography>
      </Box>

      <Box sx={{ flexGrow: 1, display: 'grid', placeItems: 'center', p: 3 }}>
        <Box component="form" onSubmit={submit} sx={{ width: 1, maxWidth: 420 }}>
          <Box sx={{ display: { md: 'none' }, mb: 4 }}><Logo /></Box>
          <Typography variant="h5" component="h1">Sign in</Typography>
          <Typography variant="body2" sx={{ color: 'text.secondary', mt: 1, mb: 4 }}>Use your work account.</Typography>
          <Stack spacing={3}>
            {sessionExpired && !error && <Alert severity="info">Your session ended. Please sign in again.</Alert>}
            {error && <Alert severity="error">{error}</Alert>}
            <TextField label="Email" type="email" value={email} onChange={(e) => setEmail(e.target.value)} required autoComplete="username" fullWidth />
            <TextField
              label="Password"
              type={showPassword ? 'text' : 'password'}
              value={password}
              onChange={(e) => setPassword(e.target.value)}
              required
              autoComplete="current-password"
              fullWidth
              slotProps={{
                input: {
                  endAdornment: (
                    <InputAdornment position="end">
                      <IconButton aria-label={showPassword ? 'Hide password' : 'Show password'} onClick={() => setShowPassword((s) => !s)} edge="end">
                        {showPassword ? <VisibilityOff /> : <Visibility />}
                      </IconButton>
                    </InputAdornment>
                  ),
                },
              }}
            />
            <Button type="submit" size="large" variant="contained" color="inherit" loading={busy} fullWidth>
              Sign in
            </Button>
          </Stack>
          {import.meta.env.DEV && (
            <Box sx={{ mt: 4 }}>
              <Typography variant="caption" sx={{ color: 'text.secondary' }}>
                Demo accounts (password Password123!), click to fill:
              </Typography>
              <Stack direction="row" sx={{ flexWrap: 'wrap', gap: 1, mt: 1 }}>
                {DEMO_USERS.map((u) => (
                  <Chip key={u} label={u} size="small" variant="outlined" onClick={() => { setEmail(`${u}@example.com`); setPassword('Password123!') }} />
                ))}
              </Stack>
            </Box>
          )}
        </Box>
      </Box>
    </Box>
  )
}
