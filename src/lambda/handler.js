/**
 * Lambda handler for SQS-triggered email processing.
 */

async function processRecord(record) {
  const body = JSON.parse(record.body);
  console.log(
    `[EMAIL] MessageId: ${record.messageId} | To: ${body.to} | Subject: ${body.subject}`
  );
}

exports.handler = async (event, context) => {
  console.log(`Lambda invoked - ${event.Records.length} record(s), requestId=${context.awsRequestId}`);

  for (const record of event.Records) {
    await processRecord(record);
  }

  return { batchItemFailures: [] };
};