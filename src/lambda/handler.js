/**
 * Lambda handler for SQS-triggered email processing.
 * Step 2.5 - partial batch failure reporting via batchItemFailures.
 * Step 2.6 - log ApproximateReceiveCount for DLQ experiment.
 */

async function processRecord(record) {
  const receiveCount = record.attributes?.ApproximateReceiveCount || '?';
  console.log(`[RECEIVE] ApproximateReceiveCount=${receiveCount}`);

  const body = JSON.parse(record.body);

  // Experiment hook: subject starting with "FAIL:" simulates a poison message
  if (body.subject.startsWith('FAIL:')) {
    throw new Error(`Simulated processing failure (subject: ${body.subject})`);
  }

  console.log(
    `[EMAIL] MessageId: ${record.messageId} | To: ${body.to} | Subject: ${body.subject}`
  );
}

exports.handler = async (event, context) => {
  console.log(`Lambda invoked - ${event.Records.length} record(s), requestId=${context.awsRequestId}`);

  const batchItemFailures = [];

  for (const record of event.Records) {
    try {
      await processRecord(record);
    } catch (err) {
      console.error(`[ERROR] MessageId ${record.messageId} failed: ${err.message}`);
      batchItemFailures.push({ itemIdentifier: record.messageId });
    }
  }

  console.log(`[BATCH] Success: ${event.Records.length - batchItemFailures.length}, Failed: ${batchItemFailures.length}`);

  return { batchItemFailures };
};