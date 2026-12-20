import type { GridPaginationModel } from '@mui/x-data-grid'
import { useState } from 'react'

export const PAGE_SIZE_OPTIONS = [25, 50, 100]

/**
 * Server-side paging for a DataGrid backed by a paginated API
 * (`?page=` from 1, `?per_page=`; the backend's Pagination concern).
 *
 * - `gridProps`: spread onto <DataGrid>.
 * - `params`: add to the API query, and to the `useApi` deps.
 * - `resetPage()`: call when a filter or the sort changes, so the new
 *   results start on page 1.
 */
export function useServerPagination(pageSize = 25) {
  const [model, setModel] = useState<GridPaginationModel>({ page: 0, pageSize })
  return {
    gridProps: {
      paginationMode: 'server' as const,
      paginationModel: model,
      onPaginationModelChange: setModel,
      pageSizeOptions: PAGE_SIZE_OPTIONS,
    },
    params: { page: model.page + 1, per_page: model.pageSize },
    resetPage: () => setModel((current) => (current.page === 0 ? current : { ...current, page: 0 })),
  }
}
