require('dotenv').config();
const {
  ReceiveMessageCommand,
  DeleteMessageCommand,
} = require('@aws-sdk/client-sqs');
const { sqsClient } = require('../config/sqs');

const QUEUE_URL = process.env.SQS_QUEUE_URL;
const POLL_WAIT_SECONDS = 10;
const EXPERIMENT_SKIP_DELETE = process.env.EXPERIMENT_SKIP_DELETE === 'true';
const EXPERIMENT_ALWAYS_FAIL = process.env.EXPERIMENT_ALWAYS_FAIL === 'true';
const APP_DEDUPE = process.env.APP_DEDUPE === 'true';

// In-memory dedupe store (learning demo only - production uses Redis/DB)
const processedEmailKeys = new Set();

if (!QUEUE_URL) {
  console.error('Missing SQS_QUEUE_URL in .env - copy .env.example to .env and set your queue URL.');
  process.exit(1);
}

function getEmailDedupeKey(message) {
  const body = JSON.parse(message.Body);
  return `${body.to}|${body.subject}`;
}

async function deleteMessage(message) {
  const deleteCommand = new DeleteMessageCommand({
    QueueUrl: QUEUE_URL,
    ReceiptHandle: message.ReceiptHandle,
  });
  await sqsClient.send(deleteCommand);
  console.log('[OK] Message deleted from queue');
}

async function processMessage(message) {
  if (EXPERIMENT_ALWAYS_FAIL) {
    throw new Error('Simulated processing failure (Step 8 DLQ experiment)');
  }

  const body = JSON.parse(message.Body);
  console.log(`[EMAIL] MessageId: ${message.MessageId} | To: ${body.to} | Subject: ${body.subject}`);
}

async function pollForever() {
  console.log(`Worker started (pid ${process.pid}) - polling for messages...`);
  console.log(`Queue URL: ${QUEUE_URL}`);

  if (EXPERIMENT_SKIP_DELETE) {
    console.log('[EXPERIMENT] EXPERIMENT_SKIP_DELETE=true - messages will NOT be deleted');
    console.log('[EXPERIMENT] Watch for redelivery after visibility timeout');
  }

  if (EXPERIMENT_ALWAYS_FAIL) {
    console.log('[EXPERIMENT] EXPERIMENT_ALWAYS_FAIL=true - processing always throws');
    console.log('[EXPERIMENT] After maxReceiveCount, message should move to DLQ');
  }

  if (APP_DEDUPE) {
    console.log('[DEDUPE] APP_DEDUPE=true - worker skips duplicate to|subject (in-memory, this process only)');
  }

  while (true) {
    const receiveCommand = new ReceiveMessageCommand({
      QueueUrl: QUEUE_URL,
      MaxNumberOfMessages: 1,
      WaitTimeSeconds: POLL_WAIT_SECONDS,
      AttributeNames: ['ApproximateReceiveCount'],
    });

    const result = await sqsClient.send(receiveCommand);

    if (!result.Messages || result.Messages.length === 0) {
      continue;
    }

    for (const message of result.Messages) {
      const receiveCount = message.Attributes?.ApproximateReceiveCount || '?';
      console.log(`[RECEIVE] ApproximateReceiveCount=${receiveCount}`);

      try {
        if (APP_DEDUPE) {
          const dedupeKey = getEmailDedupeKey(message);

          if (processedEmailKeys.has(dedupeKey)) {
            console.log(`[DEDUPE] Duplicate email key "${dedupeKey}" - skipping send, deleting message`);
            if (!EXPERIMENT_SKIP_DELETE) {
              await deleteMessage(message);
            }
            continue;
          }
        }

        await processMessage(message);

        if (APP_DEDUPE) {
          processedEmailKeys.add(getEmailDedupeKey(message));
        }

        if (EXPERIMENT_SKIP_DELETE) {
          console.log('[EXPERIMENT] Skipping delete - message is invisible to other consumers');
          console.log('[EXPERIMENT] It will become visible again after visibility timeout');
          continue;
        }

        await deleteMessage(message);
      } catch (err) {
        console.error('[ERROR] Processing failed - message NOT deleted:', err.message);
        console.error('[INFO] Message will reappear after visibility timeout');
      }
    }
  }
}

pollForever().catch((err) => {
  console.error('Worker crashed:', err);
  process.exit(1);
});
