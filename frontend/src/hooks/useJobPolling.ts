import { useCallback, useState } from 'react'
import { api, ApiError } from '../api/client'
import type { ExportFile, ExportKind } from '../types'
import { errorMessage } from '../utils/errors'
import { usePolling } from './usePolling'

export type JobState =
  | { phase: 'idle' }
  | { phase: 'running'; job: ExportFile }
  | { phase: 'done'; job: ExportFile }
  | { phase: 'error'; message: string; job?: ExportFile }

/**
 * Requests a background export, polls until it finishes, then downloads it.
 * Expired files (410) and failures are reported as messages.
 */
export function useJobPolling() {
  const [state, setState] = useState<JobState>({ phase: 'idle' })
  const running = state.phase === 'running'
  const jobId = state.phase === 'running' ? state.job.id : null

  const download = useCallback(async (job: ExportFile) => {
    try {
      await api.download(`/exports/${job.id}/download`, job.filename ?? `export-${job.id}`)
      setState({ phase: 'done', job })
    } catch (e) {
      const message = e instanceof ApiError && e.status === 410
        ? 'This file has expired. Generate it again.'
        : errorMessage(e)
      setState({ phase: 'error', message, job })
    }
  }, [])

  usePolling(() => {
    if (jobId === null) return
    api.get<ExportFile>(`/exports/${jobId}`).then(
      (job) => {
        if (job.status === 'completed') void download(job)
        else if (job.status === 'failed') setState({ phase: 'error', message: job.error ?? 'Export failed', job })
        else setState({ phase: 'running', job })
      },
      (e: unknown) => setState({ phase: 'error', message: errorMessage(e) }),
    )
  }, running)

  const start = useCallback(async (kind: ExportKind, params: Record<string, unknown> = {}) => {
    try {
      const job = await api.post<ExportFile>('/exports', { kind, params })
      setState({ phase: 'running', job })
    } catch (e) {
      setState({ phase: 'error', message: errorMessage(e) })
    }
  }, [])

  const reset = useCallback(() => setState({ phase: 'idle' }), [])
  return { state, start, download, reset }
}
