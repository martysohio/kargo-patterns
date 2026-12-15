# Kargo multiple-warehouses pattern

Three Warehouses (frontend, backend, worker), each with a git subscription to
this repo https://github.com/martysohio/kargo-patterns on its own path.

All three feed a single stage called dev.

dev then promotes to uat, and uat to prod.
