# SQS Notes

Living reference for SQS concepts learned during this project.

---

## Definitions

*(Filled in as we learn - placeholders for now)*

| Term | Definition | Learned in step |
|------|------------|-----------------|
| **SQS** | Simple Queue Service - managed message queue | TBD |
| **Producer** | Sends messages to a queue | TBD |
| **Consumer** | Receives and processes messages | TBD |
| **Queue URL** | Unique address of a queue used in API calls | TBD |
| **Visibility timeout** | Period after receive when message is hidden from other consumers | TBD |
| **DLQ** | Dead Letter Queue - receives messages that failed processing repeatedly | TBD |
| **Standard queue** | Default; best-effort ordering; at-least-once delivery | TBD |
| **FIFO queue** | Strict ordering; exactly-once processing (with deduplication) | TBD |

---

## Message lifecycle

```
SendMessage -> [Queue] -> ReceiveMessage -> (invisible to others) -> Process -> DeleteMessage
                                    |
                          visibility timeout expires
                                    |
                          message visible again (retry)
```

*We will fill this in with observations from experiments.*

---

## Visibility timeout

*To be documented after Step 7 experiment.*

---

## Dead Letter Queue (DLQ)

*To be documented after Step 8 experiment.*

---

## Standard vs FIFO

*To be documented after Step 9 comparison.*

---

## Common interview questions

1. Why does SQS not delete a message when you receive it?
2. What happens if a worker crashes after receiving but before deleting?
3. When would you use a FIFO queue over a standard queue?
4. What is a Dead Letter Queue for?

*Add your own answers here as you learn.*

---

## Lessons learned during implementation

### Step 1 - Repository skeleton

- Separating `api/` and `worker/` mirrors how production systems deploy producers and consumers independently.
- Learning docs are as important as code for a multi-session project.

---

## Milestone summaries

*(Added at end of each major SQS milestone)*
