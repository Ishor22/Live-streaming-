export const metadata = { title: 'Privacy Policy — LiveStream' };

// DRAFT. Have this reviewed and completed by the operator before publishing.
export default function Privacy() {
  return (
    <>
      <h1>Privacy Policy</h1>
      <p><em>Draft — not yet legally reviewed. Add the operator name and contact address.</em></p>
      <h2>What we store</h2>
      <p>Email address, username, display name, profile picture, a salted hash of your password,
        who you follow or block, your comments, likes, reports and broadcast history, and a push
        notification token if you allow notifications.</p>
      <h2>Live video and audio</h2>
      <p>Camera and microphone are used only while you preview or broadcast. Live media is carried
        by LiveKit Cloud and is not recorded by this service.</p>
      <h2>Service providers</h2>
      <p>Vercel (hosting), Neon (database), LiveKit (video), Google Firebase (notifications) and
        Resend (password reset email).</p>
      <h2>Deleting your data</h2>
      <p>Delete your account in the app under Settings. This removes your profile, comments, likes
        and broadcast history. To request deletion without the app, contact the operator.</p>
    </>
  );
}
