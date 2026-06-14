require('dotenv').config();
const express = require('express');
const { SendMessageCommand } = require('@aws-sdk/client-sqs');
const { sqsClient } = require('../config/sqs');

const app = express();
const PORT = process.env.PORT || 3000;
const QUEUE_URL = process.env.SQS_QUEUE_URL;

if (!QUEUE_URL) {
  console.error('Missing SQS_QUEUE_URL in .env - copy .env.example to .env and set your queue URL.');
  process.exit(1);
}

app.use(express.json());

app.post('/send-email', async (req, res) => {
  const { to, subject } = req.body;

  if (!to || !subject) {
    return res.status(400).json({ error: 'to and subject are required' });
  }

  try {
    const messageBody = JSON.stringify({ to, subject });

    const command = new SendMessageCommand({
      QueueUrl: QUEUE_URL,
      MessageBody: messageBody,
    });

    const result = await sqsClient.send(command);

    return res.status(202).json({
      message: 'Email queued',
      messageId: result.MessageId,
    });
  } catch (err) {
    console.error('Failed to send message:', err);
    return res.status(500).json({ error: 'Failed to queue email' });
  }
});

app.listen(PORT, () => {
  console.log(`API listening on http://localhost:${PORT}`);
  console.log(`Queue URL: ${QUEUE_URL}`);
});