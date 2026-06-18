/**
 * Send multiple test emails to SQS for Step 2.5 batch experiment.
 * Usage: node scripts/send-batch-test-emails.js [queueUrl]
 */

require('dotenv').config();
const { SendMessageCommand } = require('@aws-sdk/client-sqs');
const { sqsClient } = require('../src/config/sqs');

const queueUrl = process.argv[2] || process.env.SQS_QUEUE_URL;

const testMessages = [
  { to: 'alice@example.com', subject: 'Batch test 1 - ok' },
  { to: 'bob@example.com', subject: 'Batch test 2 - ok' },
  { to: 'poison@example.com', subject: 'FAIL: poison message' },
  { to: 'carol@example.com', subject: 'Batch test 4 - ok' },
  { to: 'dave@example.com', subject: 'Batch test 5 - ok' },
];

if (!queueUrl) {
  console.error('Missing queue URL. Pass as arg or set SQS_QUEUE_URL in .env');
  process.exit(1);
}

async function main() {
  const sent = [];

  for (const msg of testMessages) {
    const result = await sqsClient.send(
      new SendMessageCommand({
        QueueUrl: queueUrl,
        MessageBody: JSON.stringify(msg),
      })
    );
    sent.push({ messageId: result.MessageId, ...msg });
    console.log(`Queued: ${result.MessageId} | ${msg.subject}`);
  }

  console.log('');
  console.log(JSON.stringify({ count: sent.length, messages: sent }, null, 2));
}

main().catch((err) => {
  console.error(err.message);
  process.exit(1);
});
