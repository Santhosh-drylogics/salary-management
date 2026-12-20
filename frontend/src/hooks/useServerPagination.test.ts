import { act, renderHook } from '@testing-library/react'
import { describe, expect, it } from 'vitest'
import { PAGE_SIZE_OPTIONS, useServerPagination } from './useServerPagination'

describe('useServerPagination', () => {
  it('starts on the first page and sends 1-based page numbers to the API', () => {
    const { result } = renderHook(() => useServerPagination(50))
    expect(result.current.params).toEqual({ page: 1, per_page: 50 })
    expect(result.current.gridProps).toMatchObject({
      paginationMode: 'server', paginationModel: { page: 0, pageSize: 50 }, pageSizeOptions: PAGE_SIZE_OPTIONS,
    })
  })

  it('follows the grid when the user changes page or page size', () => {
    const { result } = renderHook(() => useServerPagination())
    act(() => result.current.gridProps.onPaginationModelChange({ page: 2, pageSize: 100 }))
    expect(result.current.params).toEqual({ page: 3, per_page: 100 })
  })

  it('goes back to page 1, keeping the page size, when a filter changes', () => {
    const { result } = renderHook(() => useServerPagination())
    act(() => result.current.gridProps.onPaginationModelChange({ page: 4, pageSize: 50 }))
    act(() => result.current.resetPage())
    expect(result.current.params).toEqual({ page: 1, per_page: 50 })
  })

  it('keeps the same model when already on page 1, so nothing refetches', () => {
    const { result } = renderHook(() => useServerPagination())
    const before = result.current.gridProps.paginationModel
    act(() => result.current.resetPage())
    expect(result.current.gridProps.paginationModel).toBe(before)
  })
})
