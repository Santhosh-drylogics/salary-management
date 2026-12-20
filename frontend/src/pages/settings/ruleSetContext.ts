import { createContext, useContext } from 'react'
import type { IndiaParams } from './ruleSetParams'

export interface RuleSetEditorState {
  params: IndiaParams
  /** Sets the value at a JSON pointer; `undefined` removes it. */
  set: (path: string, value: unknown) => void
  readOnly: boolean
  /** API validation errors keyed by JSON pointer. */
  errors: Record<string, string>
}

export const RuleSetEditorContext = createContext<RuleSetEditorState | null>(null)

export function useRuleSetEditor() {
  const ctx = useContext(RuleSetEditorContext)
  if (!ctx) throw new Error('useRuleSetEditor must be used inside RuleSetEditorContext')
  return ctx
}
