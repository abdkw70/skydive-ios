// Apache-2.0. CPU-only screen choice scorer. Invoke serially, never on main.
#include <stdio.h>
#include <math.h>
#include <string.h>
#include <pthread.h>
#if __has_include(<llama/llama.h>)
#include <llama/llama.h>
#else
#include "llama.h"
#endif
static pthread_once_t init_once = PTHREAD_ONCE_INIT;
int dive_rank(const char * path, const char * prompt, int count) {
    if (!path || !prompt || !*prompt || count < 1 || count > 9 || strlen(prompt)>4096) return -1;
    pthread_once(&init_once, llama_backend_init);
    struct llama_model_params mp=llama_model_default_params();
    mp.n_gpu_layers=0;
    struct llama_model *m=llama_model_load_from_file(path,mp);
    if(!m) return -1;
    const struct llama_vocab *v=llama_model_get_vocab(m);
    struct llama_context_params cp=llama_context_default_params();
    cp.n_ctx=768;cp.n_batch=768;cp.n_ubatch=128;cp.n_threads=2;cp.n_threads_batch=2;
    struct llama_context *ctx=llama_init_from_model(m,cp);
    int ans=-1;
    llama_token tokens[768];
    int n=llama_tokenize(v,prompt,(int)strlen(prompt),tokens,768,false,true);
    if(ctx && n>0 && n<768 && !llama_decode(ctx,llama_batch_get_one(tokens,n))) {
        float *logits=llama_get_logits_ith(ctx,-1);
        float best=-INFINITY,second=-INFINITY;
        for(int i=0;logits && i<=count;i++) {
            char digit=(char)('0'+i);
            llama_token id;
            if(llama_tokenize(v,&digit,1,&id,1,false,false)!=1 || id<0 || id>=llama_vocab_n_tokens(v)) {ans=-1;break;}
            float score=logits[id];
            if(score>best){second=best;best=score;ans=i;}
            else if(score>second)second=score;
        }
        if(!isfinite(best) || best-second<0.6f)ans=0;
    }
    if(ctx) llama_free(ctx);
    llama_model_free(m);
    return ans;
}
#ifdef DIVE_TEST
int main(int argc,char **argv){
    if(argc!=4)return 2;
    int n=dive_rank(argv[1],argv[2],argv[3][0]-'0');
    printf("%d\n",n);
    return n<0;
}
#endif
