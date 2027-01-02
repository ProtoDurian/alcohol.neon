import { FriendsView } from '../../src/features/friends/friendsView';
import { useScreenParams } from '../../src/ui';

export default function Friends() {
  const { inviteCode } = useScreenParams<{ inviteCode?: string }>();
  return <FriendsView tab inviteCode={inviteCode} />;
}
