# Experiments Log

Intentional failures and observations. **Predict first, then run, then record.**

---

## How to use this file

For each experiment:

1. **Hypothesis** - What do you think will happen?
2. **Steps** - What you changed or broke
3. **Observed** - What actually happened
4. **Takeaway** - Why SQS behaved that way

---

## Experiments

*(None yet - we start experiments after the worker is running.)*

### Planned experiments

| # | Experiment | Phase 1 step |
|---|------------|--------------|
| 1 | Receive message but do not delete - observe redelivery after visibility timeout | Step 7 |
| 2 | Worker always fails - messages move to DLQ | Step 8 |
| 3 | Send to standard vs FIFO - compare ordering | Step 9 |

---

## Predictions vs outcomes

| Experiment | Your prediction | Actual outcome |
|------------|-----------------|----------------|
| - | - | - |
