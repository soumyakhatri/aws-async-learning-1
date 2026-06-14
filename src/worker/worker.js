require('dotenv').config();
const {
  ReceiveMessageCommand,
  DeleteMessageCommand,
} = require('@aws-sdk/client-sqs');
const { sqsClient } = require('../config/sqs');

const QUEUE_URL = process.env.SQS_QUEUE_URL;
const POLL_WAIT_SECONDS = 10;

if (!QUEUE_URL) {
  console.error('Missing SQS_QUEUE_URL in .env - copy .env.example to .env and set your queue URL.');
  process.exit(1);
}

async function processMessage(message) {
  const body = JSON.parse(message.Body);
  console.log(`[EMAIL] To: ${body.to} | Subject: ${body.subject}`);
}

async function pollForever() {
  console.log('Worker started - polling for messages...');
  console.log(`Queue URL: ${QUEUE_URL}`);

  while (true) {
    const receiveCommand = new ReceiveMessageCommand({
      QueueUrl: QUEUE_URL,
      MaxNumberOfMessages: 1,
      WaitTimeSeconds: POLL_WAIT_SECONDS,
    });

    const result = await sqsClient.send(receiveCommand);

    if (!result.Messages || result.Messages.length === 0) {
      continue;
    }

    for (const message of result.Messages) {
      try {
        await processMessage(message);

        const deleteCommand = new DeleteMessageCommand({
          QueueUrl: QUEUE_URL,
          ReceiptHandle: message.ReceiptHandle,
        });
        await sqsClient.send(deleteCommand);

        console.log('[OK] Message deleted from queue');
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