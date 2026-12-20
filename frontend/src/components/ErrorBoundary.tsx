import Alert from '@mui/material/Alert'
import AlertTitle from '@mui/material/AlertTitle'
import Button from '@mui/material/Button'
import { Component, type ErrorInfo, type ReactNode } from 'react'

interface State { error: Error | null }

/** Keeps a crash in one page from blanking the whole app. Reset by remounting (keyed by path). */
export class ErrorBoundary extends Component<{ children: ReactNode }, State> {
  state: State = { error: null }

  static getDerivedStateFromError(error: Error): State {
    return { error }
  }

  componentDidCatch(error: Error, info: ErrorInfo) {
    console.error('Page crashed', error, info.componentStack)
  }

  render() {
    if (!this.state.error) return this.props.children
    return (
      <Alert
        severity="error" sx={{ mt: 3 }}
        action={<Button color="inherit" size="small" onClick={() => window.location.reload()}>Reload</Button>}
      >
        <AlertTitle>Something went wrong on this page</AlertTitle>
        {this.state.error.message}
      </Alert>
    )
  }
}
