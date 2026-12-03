import { requireOptionalNativeModule } from 'expo';
import { Platform } from 'react-native';

type PocketAI = {
  availability(): Promise<string>;
  respond(question: string): Promise<string>;
  extract(source: string): Promise<unknown>;
};

export default Platform.OS === 'ios'
  ? requireOptionalNativeModule<PocketAI>('PocketAI')
  : null;
