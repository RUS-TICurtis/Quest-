<#
.SYNOPSIS
  Deletes unused Supabase Edge Functions from the linked project.
.DESCRIPTION
  Run with -DryRun first to preview which functions will be deleted.
#>
param(
  [switch]$DryRun
)

$unusedFunctions = @(
  "admin-moderate-video",
  "admin-view-reports",
  "aggregate-engagement",
  "backfill-mux",
  "broadcast-announcement",
  "creator-application-review",
  "fetch-daily-trending",
  "fetch-youtube-trailers",
  "fix-stuck-video",
  "join-waitlist",
  "notify-airing-today",
  "process-email-queue",
  "process-notification-jobs",
  "queue-email",
  "recalculate-community-trending",
  "recalculate-post-trending",
  "store-deletion-request"
)

foreach ($fn in $unusedFunctions) {
  if ($DryRun) {
    Write-Host "[DryRun] Would delete: $fn" -ForegroundColor Yellow
  } else {
    Write-Host "Deleting $fn..." -ForegroundColor Cyan
    supabase functions delete $fn --yes
  }
}

Write-Host "Done." -ForegroundColor Green
