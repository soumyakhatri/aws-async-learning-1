/**
 * Invoke the Lambda handler locally with a mock SQS event.
 * Usage: node scripts/invoke-handler-local.js
 */

const { handler } = require('../src/lambda/handler');

const mockEvent = {
  Records: [
    {
      messageId: 'mock-message-id-001',
      receiptHandle: 'mock-receipt-handle',
      body: JSON.stringify({ to: 'user@example.com', subject: 'Hello from mock SQS event' }),
      eventSource: 'aws:sqs',
      awsRegion: 'us-east-1',
    },
    {
      messageId: 'mock-message-id-002',
      receiptHandle: 'mock-receipt-handle-2',
      body: JSON.stringify({ to: 'another@example.com', subject: 'Batch message two' }),
      eventSource: 'aws:sqs',
      awsRegion: 'us-east-1',
    },
  ],
};

const mockContext = {
  awsRequestId: 'local-mock-request-id',
  functionName: 'email-processor',
};

handler(mockEvent, mockContext)
  .then((result) => {
    console.log('[DONE] Handler returned:', JSON.stringify(result));
  })
  .catch((err) => {
    console.error('[ERROR] Handler threw:', err);
    process.exit(1);
  });