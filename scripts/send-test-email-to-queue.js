/**
 * Send a test email message to SQS (same JSON shape as the Express API).
 * Usage: node scripts/send-test-email-to-queue.js [queueUrl] [to] [subject]
 */

require('dotenv').config();
const { SendMessageCommand } = require('@aws-sdk/client-sqs');
const { sqsClient } = require('../src/config/sqs');

const queueUrl = process.argv[2] || process.env.SQS_QUEUE_URL;
const to = process.argv[3] || 'lambda-test@example.com';
const subject = process.argv[4] || 'SQS trigger test';

if (!queueUrl) {
  console.error('Missing queue URL. Pass as arg or set SQS_QUEUE_URL in .env');
  process.exit(1);
}

async function main() {
  const result = await sqsClient.send(
    new SendMessageCommand({
      QueueUrl: queueUrl,
      MessageBody: JSON.stringify({ to, subject }),
    })
  );
  console.log(JSON.stringify({ messageId: result.MessageId, to, subject }));
}

main().catch((err) => {
  console.error(err.message);
  process.exit(1);
});