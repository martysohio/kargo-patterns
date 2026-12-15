# Kargo multiple-warehouses pattern

Three Warehouses (frontend, backend, worker), each with a git subscription to
this repo https://github.com/martysohio/kargo-patterns on its own path.

All three feed a single stage called frontend (the first stage was originally called dev).

frontend then promotes to uat, and uat to prod.
